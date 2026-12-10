# cloud-platform-lab

[![terraform](https://github.com/Jeluva/cloud-platform-lab/actions/workflows/terraform.yml/badge.svg)](https://github.com/Jeluva/cloud-platform-lab/actions/workflows/terraform.yml)
[![k8s](https://github.com/Jeluva/cloud-platform-lab/actions/workflows/k8s.yml/badge.svg)](https://github.com/Jeluva/cloud-platform-lab/actions/workflows/k8s.yml)

Laboratorio de plataforma cloud que corre entero gratis, en una PC o en GitHub Actions, sin cuenta de AWS ni tarjeta. Tiene dos mitades:

| Mitad | Qué muestra | Dónde corre |
|---|---|---|
| **AWS con Terraform** | VPC, IAM de mínimo privilegio, S3, SQS con cola de errores, DynamoDB, Lambda en Python y alarmas de CloudWatch, en módulos y con `terraform test` | [LocalStack](https://github.com/localstack/localstack), que emula AWS en Docker |
| **Kubernetes** | Cluster de 3 nodos, Helm, GitOps con ArgoCD, Prometheus, Grafana, Loki, Kafka con Strimzi, una app productora y consumidora con métricas, y Linkerd | [kind](https://kind.sigs.k8s.io/), Kubernetes dentro de Docker |

Cada mitad tiene su propio pipeline de CI que la levanta de cero, la prueba y la tira abajo en cada push.

## Arquitectura

```
AWS (LocalStack)                              Kubernetes (kind)
----------------                              -----------------
SQS events ──> Lambda (Python) ──> DynamoDB   producer ──> Kafka (Strimzi, KRaft) ──> consumer
   │  3 fallos                                    │                                      │
   └──> DLQ ──> alarma CloudWatch                 └──── /metrics ──> Prometheus <────────┘
S3 (versionado, cifrado, sin acceso público)                          │
VPC con subredes públicas y privadas            logs ──> Alloy ──> Loki ──> Grafana (dashboard)
IAM: rol de la Lambda con permisos mínimos      ArgoCD (app-of-apps) mantiene todo sincronizado con este repo
                                                Linkerd: mTLS entre los pods de la app
```

## Cómo correrlo

Requisitos: Docker, Terraform, kind, kubectl y Helm. En Windows, Git for Windows para los scripts.

**AWS sobre LocalStack** (detalle en [docs/aws.md](docs/aws.md)):

```bash
docker compose -f localstack/docker-compose.yml up -d
cd terraform
terraform init && terraform apply
terraform test
terraform destroy
```

**Kubernetes** (detalle en [docs/kubernetes.md](docs/kubernetes.md)):

```bash
./scripts/up.sh                                # todo
SKIP_LINKERD=1 SKIP_ARGOCD=1 ./scripts/up.sh   # modo poca RAM
./scripts/smoke.sh
./scripts/down.sh
```

Grafana queda en http://localhost:30030, Prometheus en http://localhost:30090 y ArgoCD en http://localhost:30080.

## Qué se prueba en CI

- **terraform.yml:** tests unitarios de la Lambda, `fmt`, `validate`, `plan`, `apply` contra LocalStack, un mensaje de punta a punta (SQS → Lambda → DynamoDB), `terraform test` y `destroy`.
- **k8s.yml:** `helm lint`, `kubeconform` y `shellcheck`. Después crea un cluster kind, instala monitoring, Kafka, la app y Linkerd, corre el smoke test y valida los manifiestos de ArgoCD contra el API server.

## Decisiones y límites

- LocalStack Community no cobra pero emula: algunas cosas (la `redrive_allow_policy` de SQS, tags de alarmas, `logging_config` de Lambda) no se comportan igual que en AWS. Están anotadas en [docs/aws.md](docs/aws.md).
- La Lambda no va dentro de la VPC: en AWS real necesitaría un NAT gateway, que cuesta plata.
- Es un laboratorio, no producción: un solo control plane, Kafka de un nodo, contraseñas de ejemplo y sin persistencia. Los límites están listados en cada doc.

## Licencia

MIT
