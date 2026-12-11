# Kubernetes: el laboratorio de plataforma

Esta es la mitad de Kubernetes del repo. Todo corre gratis en tu máquina con [kind](https://kind.sigs.k8s.io/) (Kubernetes dentro de Docker). No hay cuenta de AWS ni costo de nube. La idea es mostrar el flujo de trabajo de un cluster tipo EKS: Helm, GitOps con ArgoCD, observabilidad, un bus de mensajes y una malla de servicios.

## Arquitectura

```
kind (1 control-plane + 2 workers)
|
|-- ns argocd      ArgoCD (GitOps, app-of-apps)
|-- ns monitoring  Prometheus + Grafana (kube-prometheus-stack), Loki, Alloy
|-- ns kafka       Strimzi (operador) + Kafka KRaft de 1 nodo + KafkaTopic demo-events
|-- ns demo        kafka-demo-producer y kafka-demo-consumer (Python con confluent-kafka), meshed con Linkerd
`-- ns linkerd     Linkerd (service mesh, mTLS entre pods)
```

Flujo de datos: el producer escribe un mensaje por segundo en el topic `demo-events`, el consumer lo lee y calcula el lag. Usan confluent-kafka (librdkafka): el producer con acks=all e idempotencia, el consumer con commit manual después de procesar (at-least-once). Los dos exponen `/metrics`; Prometheus los scrapea con un `ServiceMonitor`. Alloy lee los logs de todos los pods y los manda a Loki. Grafana junta métricas y logs en un dashboard (`Platform Lab: cluster y kafka-demo`) que se carga solo desde un ConfigMap con el label `grafana_dashboard`.

## Estructura de carpetas

| Ruta | Qué hay |
|---|---|
| `k8s/kind-config.yaml` | Cluster de 3 nodos y NodePorts mapeados al host (Grafana 30030, Prometheus 30090, ArgoCD 30080) |
| `k8s/monitoring/values/` | Values de Helm de kube-prometheus-stack, Loki y Alloy (versión "lite") |
| `k8s/monitoring/manifests/` | Dashboard de Grafana como ConfigMap |
| `k8s/kafka/values/`, `k8s/kafka/manifests/` | Operador Strimzi y los CR de Kafka, KafkaNodePool y KafkaTopic |
| `k8s/argocd/` | Values de ArgoCD, `root-app.yaml` y las Applications hijas en `apps/` |
| `apps/kafka-demo/` | Código Python, Dockerfile y chart de Helm (Deployments, Services, ServiceMonitors) |
| `scripts/` | `up`, `down`, `smoke` (bash) y los envoltorios `up.ps1` y `down.ps1` |
| `.github/workflows/k8s.yml` | CI: validación estática y cluster kind efímero con smoke test |

## Cómo correrlo

Requisitos: Docker (con al menos 6 GB de RAM asignados para todo junto), `kind`, `kubectl`, `helm`, y `openssl` si querés Linkerd. En Windows hace falta Git for Windows (trae Git Bash y openssl).

Windows (PowerShell):

```powershell
.\scripts\up.ps1                          # todo
.\scripts\up.ps1 -SkipLinkerd -SkipArgoCD # modo poca RAM
.\scripts\down.ps1
```

`up.ps1` es un envoltorio fino: busca Git Bash y ejecuta `up.sh`, así la lógica vive en un solo lugar.

Linux, macOS o Git Bash:

```bash
./scripts/up.sh
SKIP_LINKERD=1 SKIP_ARGOCD=1 ./scripts/up.sh   # modo poca RAM
./scripts/smoke.sh                              # verificaciones
./scripts/down.sh
```

Flags disponibles: `SKIP_MONITORING`, `SKIP_KAFKA`, `SKIP_LINKERD`, `SKIP_ARGOCD`, `GITOPS`, `CLUSTER_NAME`.

Una vez arriba:

- Grafana: http://localhost:30030 (usuario `admin`, clave `admin`, solo laboratorio)
- Prometheus: http://localhost:30090
- ArgoCD: http://localhost:30080 (usuario `admin`, la clave está en el secret `argocd-initial-admin-secret`)

### Modo GitOps

Por defecto `up.sh` instala todo directo con `helm` y `kubectl`, que es lo que sirve para probar sin haber pusheado nada. Para ver ArgoCD trabajando de verdad:

```bash
GITOPS=1 ./scripts/up.sh
kubectl get applications -n argocd
```

Eso instala solo ArgoCD y aplica `k8s/argocd/root-app.yaml`. La app-of-apps apunta a `https://github.com/Jeluva/cloud-platform-lab` (rama `main`) y ArgoCD instala desde Git el resto, en orden con sync waves: operador de Kafka y Prometheus primero, después el cluster de Kafka, Loki, Alloy y los dashboards, y al final la app. Las dos formas no se mezclan en el mismo cluster porque se pisarían los releases de Helm.

## Qué demuestra cada pieza

- **Kubernetes y kind**: cluster multinodo con la misma API que EKS. Las apps tienen requests y limits, probes de liveness y readiness, `runAsNonRoot`, filesystem de solo lectura y `capabilities: drop ALL`.
- **Helm**: todo se instala con charts de versión fijada, más un chart propio (`apps/kafka-demo/chart`) con un `range` para generar producer y consumer sin repetir YAML.
- **GitOps con ArgoCD**: app-of-apps, múltiples fuentes (chart de un repo externo con `values` de este repo), sync waves, `prune` y `selfHeal`.
- **Prometheus y Grafana**: `ServiceMonitor` propio, selectores abiertos para tomar monitores de cualquier namespace, dashboard versionado como código.
- **Loki y Alloy**: logs centralizados con labels `namespace`, `pod`, `container` y `app`. Alloy reemplaza a Promtail, que está discontinuado.
- **Kafka con Strimzi**: operador, `Kafka` y `KafkaNodePool` en KRaft (sin ZooKeeper), `KafkaTopic` declarativo.
- **Linkerd**: mTLS automático entre pods por inyección de sidecar en el namespace `demo`. Los certificados se generan con openssl en cada corrida.
- **CI**: GitHub Actions con `helm/kind-action` levanta un cluster efímero, corre `up.sh` y `smoke.sh` y lo borra.

## Cómo se mapea a EKS

El flujo es el mismo, cambian los componentes que dependen de AWS:

| En este lab (kind) | En EKS |
|---|---|
| StorageClass `standard` (local-path): los PVC de Loki y Kafka viven en el disco del nodo | EBS CSI driver y StorageClass `gp3`: volúmenes EBS reales |
| NodePort y `extraPortMappings` para llegar a Grafana y ArgoCD | Ingress con AWS Load Balancer Controller (un ALB por Ingress) o un Service tipo LoadBalancer (NLB) |
| Sin identidad de AWS para los pods | IRSA o EKS Pod Identity: cada ServiceAccount asume un rol IAM, sin claves en el cluster |
| Imagen cargada con `kind load docker-image` | Imagen en ECR, con permisos por rol del nodo o IRSA |
| Nodos de Docker, fijos | Managed node groups o Karpenter, con autoscaling |
| Certificados de Linkerd generados a mano | cert-manager rotando los certificados, o un CA gestionado |
| Sin TLS ni autenticación en Kafka | Listeners TLS con SCRAM o mTLS, o directamente MSK |

La parte de Terraform de este repo (carpeta `terraform/`) es la que describiría esa infraestructura de AWS. Acá solo se prueba la capa de Kubernetes.

## Límites honestos

- **No es alta disponibilidad.** Un solo control plane, Kafka de un nodo con replicación 1, Loki de un solo binario, Prometheus sin persistencia y sin Alertmanager. Sirve para aprender y mostrar el flujo, no para producción.
- **Seguridad de laboratorio.** Grafana con `admin/admin`, ArgoCD sin TLS, Kafka sin TLS ni autenticación, certificados de Linkerd efímeros. Nada de esto va a un entorno real.
- **No hay un EKS real.** Nunca se probó contra AWS. Las diferencias de la tabla de arriba son conocimiento, no algo que haya corrido acá.
- **El modo GitOps depende de que el repo esté pusheado a GitHub.** Hasta entonces solo se validó que los manifiestos de ArgoCD sean válidos contra el API server (`kubectl apply --dry-run=server`).
- **Linkerd usa el chart de las versiones edge**, porque el repo de charts `stable` quedó clavado en la 2.14. Revisá los términos de las versiones edge antes de usarlo en algo comercial. `smoke.sh` solo corre `linkerd check` si tenés el CLI instalado; sin CLI verifica que el control plane esté Available y que los pods de `demo` tengan el sidecar `linkerd-proxy`.
- **En modo GitOps faltan dos cosas.** La imagen `kafka-demo:local` solo existe si la cargaste con `kind load docker-image` (no hay registry), y Linkerd no está en la app-of-apps porque necesita certificados generados.
- **Es pesado para una laptop.** Con monitoring y Kafka arriba los tres nodos usan entre 3 y 3,4 GB, antes de la app, Linkerd y ArgoCD; al lado de otros contenedores no entra en un Docker de 8 GB. Por eso la verificación completa corre en GitHub Actions (job `e2e` de `k8s.yml`), en un runner con 16 GB. Si Docker tiene poca RAM, el API server de kind se pone lento, pierde el leader election y los pods reinician. Para eso el etcd va en tmpfs y Grafana lleva los plugins de datasource que no se usan deshabilitados.
- **No hay seguridad de red.** No hay NetworkPolicies ni políticas de Linkerd; se omitieron para no inflar el lab.
