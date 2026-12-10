#!/usr/bin/env bash
# Levanta el laboratorio completo sobre kind.
#
# Variables (todas opcionales, valor 1 para activar):
#   SKIP_MONITORING=1  no instala Prometheus/Grafana/Loki/Alloy
#   SKIP_KAFKA=1       no instala Strimzi/Kafka ni la app kafka-demo
#   SKIP_LINKERD=1     no instala Linkerd
#   SKIP_ARGOCD=1      no instala ArgoCD
#   GITOPS=1           modo GitOps: solo ArgoCD + app-of-apps (requiere el repo pushed a GitHub);
#                      ArgoCD instala el resto desde Git. Sin GITOPS se instala todo directo con helm.
#   CLUSTER_NAME=...   nombre del cluster kind (default platform-lab)
#
# Ejemplo low-RAM (~3 GB): SKIP_LINKERD=1 SKIP_ARGOCD=1 ./scripts/up.sh
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
cd "$ROOT"

SKIP_MONITORING="${SKIP_MONITORING:-0}"; SKIP_KAFKA="${SKIP_KAFKA:-0}"
SKIP_LINKERD="${SKIP_LINKERD:-0}";       SKIP_ARGOCD="${SKIP_ARGOCD:-0}"
GITOPS="${GITOPS:-0}"
# Versiones de charts fijadas (las mismas que usan las Applications de ArgoCD)
V_KPS=95.0.0; V_LOKI=7.7.0; V_ALLOY=1.16.1; V_STRIMZI=1.3.1; V_ARGO=10.20.9; V_LINKERD=2026.12.1

for t in docker kind kubectl helm; do need "$t"; done

log "Cluster kind '$CLUSTER_NAME'"
if kind get clusters 2>/dev/null | grep -qx "$CLUSTER_NAME"; then
  echo "ya existe, lo reutilizo"
else
  kind create cluster --config k8s/kind-config.yaml --name "$CLUSTER_NAME" ${KIND_NODE_IMAGE:+--image "$KIND_NODE_IMAGE"} --wait 180s
fi
k wait --for=condition=Ready node --all --timeout=180s

log "Repos de Helm"
h repo add prometheus-community https://prometheus-community.github.io/helm-charts >/dev/null 2>&1 || true
h repo add grafana https://grafana.github.io/helm-charts >/dev/null 2>&1 || true
h repo add strimzi https://strimzi.io/charts/ >/dev/null 2>&1 || true
h repo add argo https://argoproj.github.io/argo-helm >/dev/null 2>&1 || true
h repo add linkerd-edge https://helm.linkerd.io/edge >/dev/null 2>&1 || true
h repo update >/dev/null

# Si una corrida anterior se cortó a la mitad, el release queda en pending-* y helm no deja
# reintentar: lo borramos para que el install empiece limpio.
unstick() {
  local rel="$1" ns="$2" st
  st="$(h status "$rel" -n "$ns" -o json 2>/dev/null | grep -o '"status":"[^"]*"' | head -1 | cut -d'"' -f4)" || true
  case "$st" in pending-*) echo "release $rel en estado $st, lo desinstalo"; h uninstall "$rel" -n "$ns" --no-hooks ;; esac
}
for r in "kps monitoring" "loki monitoring" "alloy monitoring" "strimzi kafka" "kafka-demo demo" "argocd argocd"; do
  unstick ${r% *} ${r#* }
done

# helm upgrade --install con 3 intentos: en equipos justos de RAM el API server de kind a veces
# responde con timeouts y el segundo intento (con imagenes ya bajadas) suele pasar.
hi() { # hi RELEASE CHART NAMESPACE [args...]
  local rel="$1" chart="$2" ns="$3" n
  shift 3
  for n in 1 2 3; do
    if h upgrade --install "$rel" "$chart" -n "$ns" "$@"; then return 0; fi
    echo "intento $n de 3 fallo para $rel, reintento en 20s"; sleep 20; unstick "$rel" "$ns"
  done
  return 1
}

# Se instala en serie a proposito: bajar muchas imagenes en paralelo satura el API server de kind
install_argocd() {
  log "ArgoCD"
  hi argocd argo/argo-cd argocd --version "$V_ARGO" --create-namespace \
    -f k8s/argocd/values.yaml --wait --timeout 8m
}

if [ "$GITOPS" = "1" ]; then
  install_argocd
  log "App-of-apps (ArgoCD instala el resto desde GitHub, rama main)"
  k apply -f k8s/argocd/root-app.yaml
  echo "Mirá el progreso con: kubectl get applications -n argocd"
  exit 0
fi

if ! skip "$SKIP_MONITORING"; then
  log "Prometheus + Grafana (kube-prometheus-stack)"
  hi kps prometheus-community/kube-prometheus-stack monitoring --version "$V_KPS" --create-namespace \
    -f k8s/monitoring/values/kube-prometheus-stack-values.yaml --wait --timeout 15m
  log "Loki"
  hi loki grafana/loki monitoring --version "$V_LOKI" \
    -f k8s/monitoring/values/loki-values.yaml --wait --timeout 8m
  log "Alloy (agente de logs)"
  hi alloy grafana/alloy monitoring --version "$V_ALLOY" \
    -f k8s/monitoring/values/alloy-values.yaml --wait --timeout 6m
  k apply -f k8s/monitoring/manifests/
fi

if ! skip "$SKIP_KAFKA"; then
  log "Strimzi (operador de Kafka)"
  hi strimzi strimzi/strimzi-kafka-operator kafka --version "$V_STRIMZI" --create-namespace \
    -f k8s/kafka/values/strimzi-values.yaml --wait --timeout 6m
  log "Kafka (KRaft, 1 nodo) + topic"
  k apply -f k8s/kafka/manifests/
  k -n kafka wait kafka/lab --for=condition=Ready --timeout=600s
  k -n kafka wait kafkatopic/demo-events --for=condition=Ready --timeout=120s
fi

if ! skip "$SKIP_LINKERD"; then
  log "Linkerd (certificados generados con openssl, solo laboratorio)"
  need openssl
  CERTS="$(mktemp -d)"; trap 'rm -rf "$CERTS"' EXIT
  CERTS_N="$CERTS"; command -v cygpath >/dev/null 2>&1 && CERTS_N="$(cygpath -m "$CERTS")"
  (
    cd "$CERTS"
    export MSYS_NO_PATHCONV=1
    openssl ecparam -name prime256v1 -genkey -noout -out ca.key
    openssl req -x509 -new -key ca.key -sha256 -days 365 -subj "/CN=root.linkerd.cluster.local" \
      -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign,cRLSign" -out ca.crt
    openssl ecparam -name prime256v1 -genkey -noout -out issuer.key
    openssl req -new -key issuer.key -subj "/CN=identity.linkerd.cluster.local" -out issuer.csr
    printf 'basicConstraints=critical,CA:TRUE,pathlen:0\nkeyUsage=critical,keyCertSign,cRLSign\n' > ext.cnf
    openssl x509 -req -in issuer.csr -CA ca.crt -CAkey ca.key -CAcreateserial -days 90 -sha256 -extfile ext.cnf -out issuer.crt
  )
  hi linkerd-crds linkerd-edge/linkerd-crds linkerd --version "$V_LINKERD" --create-namespace --wait
  hi linkerd-control-plane linkerd-edge/linkerd-control-plane linkerd --version "$V_LINKERD" \
    --set-file identityTrustAnchorsPEM="$CERTS_N/ca.crt" \
    --set-file identity.issuer.tls.crtPEM="$CERTS_N/issuer.crt" \
    --set-file identity.issuer.tls.keyPEM="$CERTS_N/issuer.key" \
    --wait --timeout 8m
fi

if ! skip "$SKIP_KAFKA"; then
  log "App kafka-demo (build + kind load + helm)"
  docker build -t kafka-demo:local apps/kafka-demo
  kind load docker-image kafka-demo:local --name "$CLUSTER_NAME"
  k create namespace demo --dry-run=client -o yaml | k apply -f -
  if ! skip "$SKIP_LINKERD"; then
    # Linkerd lee linkerd.io/inject como anotacion, no como label
    k annotate namespace demo linkerd.io/inject=enabled --overwrite
  fi
  EXTRA=()
  skip "$SKIP_LINKERD" || EXTRA+=(--set linkerdInject=true)
  skip "$SKIP_MONITORING" && EXTRA+=(--set serviceMonitor.enabled=false)
  hi kafka-demo apps/kafka-demo/chart demo ${EXTRA[@]+"${EXTRA[@]}"} --wait --timeout 5m
fi

if ! skip "$SKIP_ARGOCD"; then
  install_argocd
  echo "ArgoCD instalado. La app-of-apps (k8s/argocd/root-app.yaml) no se aplica en este modo para no"
  echo "pelear con los releases de helm: usá GITOPS=1 una vez que el repo esté en GitHub."
fi

log "Listo"
echo "Grafana:    http://localhost:30030  (admin / admin)"
echo "Prometheus: http://localhost:30090"
skip "$SKIP_ARGOCD" || echo "ArgoCD:     http://localhost:30080  (usuario admin, clave: kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d)"
echo "Verificar:  ./scripts/smoke.sh"
