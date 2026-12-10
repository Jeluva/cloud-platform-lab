#!/usr/bin/env bash
# Verificaciones del laboratorio. Detecta que componentes estan instalados y solo prueba esos.
# Sale con codigo 1 si algo falla.
set -uo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
set +e

FAILS=0
check() { # check "descripcion" segundos comando...
  local desc="$1" secs="$2"; shift 2
  if retry "$secs" "$@" >/dev/null 2>&1; then ok "$desc"; else bad "$desc"; FAILS=$((FAILS+1)); fi
}
installed() { k get ns "$1" >/dev/null 2>&1; }
raw() { k get --raw "$1" 2>/dev/null; }
# valor numerico de una consulta PromQL instantanea (vacio si no hay datos)
prom() { raw "/api/v1/namespaces/monitoring/services/kps-prometheus:9090/proxy/api/v1/query?query=$1" \
  | sed -n 's/.*"value":\[[0-9.]*,"\([0-9.eE+-]*\)"\].*/\1/p'; }
positive() { local v; v="$("$@")"; [ -n "$v" ] && awk "BEGIN{exit !($v > 0)}"; }

log "Nodos"
check "3 nodos Ready" 120 bash -c "[ \"\$(kubectl --context $KCTX get nodes --no-headers | grep -c ' Ready')\" = 3 ]"

log "Pods"
not_ready() {
  k get pods -A --no-headers | awk '$4!="Running" && $4!="Completed" && $4!="Succeeded"' | grep -q . && return 1
  k get pods -A --no-headers | awk '$4=="Running"{split($3,a,"/"); if (a[1]!=a[2]) bad=1} END{exit bad}'
}
check "todos los pods Running y Ready" 300 not_ready

if installed kafka; then
  log "Kafka"
  check "Kafka lab Ready" 300 k -n kafka wait kafka/lab --for=condition=Ready --timeout=5s
  check "KafkaTopic demo-events Ready" 60 k -n kafka wait kafkatopic/demo-events --for=condition=Ready --timeout=5s
  consumed() { raw "/api/v1/namespaces/demo/services/kafka-demo-consumer:metrics/proxy/metrics" \
    | awk '/^kafka_demo_messages_consumed_total /{exit !($2>0)}'; }
  produced() { raw "/api/v1/namespaces/demo/services/kafka-demo-producer:metrics/proxy/metrics" \
    | awk '/^kafka_demo_messages_produced_total /{exit !($2>0)}'; }
  check "producer envio mensajes" 180 produced
  check "consumer recibio mensajes (productor -> Kafka -> consumer)" 180 consumed
fi

if installed monitoring; then
  log "Monitoring"
  check "Prometheus scrapea metricas de kafka-demo" 240 positive prom 'sum(kafka_demo_messages_consumed_total)'
  check "Prometheus ve los pods del cluster (kube-state-metrics)" 120 positive prom 'count(kube_pod_info)'
  grafana() { curl -fsS -u admin:admin "http://localhost:30030/api/$1"; }
  dash() { grafana 'search?query=Platform%20Lab' | grep -q 'platform-lab'; }
  loki_ds() { grafana datasources | grep -q '"type":"loki"'; }
  check "Grafana tiene el dashboard 'Platform Lab'" 180 dash
  check "Grafana tiene el datasource Loki" 60 loki_ds
  loki_logs() { raw '/api/v1/namespaces/monitoring/services/loki:3100/proxy/loki/api/v1/query_range?query=%7Bnamespace%3D%22demo%22%7D&limit=5' \
    | grep -q '"values":\[\['; }
  check "Loki recibe logs (Alloy -> Loki)" 180 loki_logs
fi

if installed linkerd; then
  log "Linkerd"
  check "control plane de Linkerd Ready" 120 k -n linkerd wait deploy --all --for=condition=Available --timeout=5s
  # Las versiones nuevas de Linkerd inyectan el proxy como sidecar nativo (initContainers con restartPolicy Always)
  meshed() { k -n demo get pods -o jsonpath='{range .items[*]}{.spec.containers[*].name} {.spec.initContainers[*].name}{"\n"}{end}' | grep -q linkerd-proxy; }
  check "pods de demo tienen el sidecar linkerd-proxy" 120 meshed
  if command -v linkerd >/dev/null 2>&1; then
    check "linkerd check" 180 linkerd --context "$KCTX" check
  fi
fi

if installed argocd; then
  log "ArgoCD"
  check "ArgoCD server Available" 120 k -n argocd wait deploy/argocd-server --for=condition=Available --timeout=5s
  check "ArgoCD UI responde en :30080" 60 curl -fsS -o /dev/null http://localhost:30080/
fi

if ! installed monitoring && ! installed kafka && ! installed argocd && ! installed linkerd; then
  bad "no hay ningun componente instalado (up.sh fallo o no se corrio)"; FAILS=$((FAILS+1))
fi

echo
if [ "$FAILS" -eq 0 ]; then ok "smoke test completo"; else bad "$FAILS verificaciones fallaron"; exit 1; fi
