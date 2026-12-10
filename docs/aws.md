# AWS con Terraform y LocalStack

Esta parte del repo muestra Terraform contra servicios de AWS, corrido 100% gratis con LocalStack (edición community, sin cuenta, sin token y sin tarjeta). Es un laboratorio de práctica: el mismo código está pensado para apuntar a una cuenta real cambiando solo el provider, pero acá solo se probó contra LocalStack.

## Qué se arma

Un flujo chico y completo: un mensaje entra a una cola SQS, una Lambda en Python lo procesa y lo guarda en DynamoDB. Si falla varias veces, el mensaje va a una dead-letter queue y salta una alarma.

```
SQS (events) --> Lambda (python3.12) --> DynamoDB (items + GSI)
     |                  |
     | 3 fallos         +--> CloudWatch Logs (retención configurable)
     v
SQS (events-dlq) --> alarma CloudWatch (mensajes visibles >= umbral)
```

## Módulos

Todos viven en `terraform/modules/` y se llaman desde `terraform/main.tf`.

| Módulo | Qué crea |
|---|---|
| `network` | VPC, 2 subredes públicas y 2 privadas en 2 AZs (CIDR calculados con `cidrsubnet`), internet gateway, tablas de rutas y un security group (HTTPS desde la VPC, todo saliente). No hay NAT gateway a propósito: cuesta plata en AWS real. |
| `iam` | Rol de la Lambda con política de mínimo privilegio: solo `sqs:ReceiveMessage/DeleteMessage/GetQueueAttributes` sobre la cola, `dynamodb:PutItem` sobre la tabla y `logs:CreateLogStream/PutLogEvents` sobre su log group. Sin `*` en acciones ni en recursos. |
| `storage` | Bucket S3 con versionado, cifrado SSE (AES256) y block public access completo. |
| `queue` | Cola SQS con cifrado administrado, DLQ y redrive policy (`maxReceiveCount` configurable). |
| `data` | Tabla DynamoDB on-demand con clave `id`, un GSI `status-created_at-index`, cifrado y point-in-time recovery. |
| `observability` | Log group de la Lambda con retención y alarma de CloudWatch sobre `ApproximateNumberOfMessagesVisible` de la DLQ. |
| `compute` | Lambda Python empaquetada con `archive_file` desde `lambda/handler.py` y event source mapping desde SQS con `ReportBatchItemFailures` (si falla un mensaje del lote, solo ese se reintenta). |

Variables con validación (en `terraform/variables.tf`): `project`, `environment` (dev, stage, prod), `vpc_cidr`, `lambda_timeout`, `lambda_memory_mb`, `log_retention_days`, `max_receive_count` y `dlq_alarm_threshold`. Los tags (`Project`, `Environment`, `ManagedBy`) se aplican con `default_tags` del provider.

La Lambda está en `lambda/handler.py`. Espera mensajes JSON con un campo `id`; guarda `id`, `status` (por defecto `received`), el payload completo, el `message_id` de SQS y `created_at`. Un mensaje que no es JSON o no trae `id` se reporta como fallo y termina en la DLQ.

## Cómo correrlo en local

Necesitás Docker, Terraform 1.6 o más nuevo y Python 3 (solo para los tests de la Lambda).

Bash:

```bash
# 1. LocalStack
docker compose -f localstack/docker-compose.yml up -d
curl -s localhost:4566/_localstack/health

# 2. Infra
cd terraform
terraform init
terraform apply -auto-approve

# 3. Probar de punta a punta (awslocal viene dentro del contenedor)
QUEUE=$(terraform output -raw queue_url)
docker exec cloud-platform-lab-localstack awslocal sqs send-message \
  --queue-url "$QUEUE" --message-body '{"id":"prueba-1","status":"new"}'
docker exec cloud-platform-lab-localstack awslocal dynamodb get-item \
  --table-name "$(terraform output -raw table_name)" --key '{"id":{"S":"prueba-1"}}'

# 4. Tests
terraform test
(cd ../lambda && python -m unittest discover -s tests -v)

# 5. Limpiar
terraform destroy -auto-approve
docker compose -f ../localstack/docker-compose.yml down
```

PowerShell:

```powershell
docker compose -f localstack/docker-compose.yml up -d
Invoke-RestMethod http://localhost:4566/_localstack/health

cd terraform
terraform init
terraform apply -auto-approve

$queue = terraform output -raw queue_url
$table = terraform output -raw table_name
docker exec cloud-platform-lab-localstack awslocal sqs send-message `
  --queue-url $queue --message-body '{\"id\":\"prueba-1\",\"status\":\"new\"}'
docker exec cloud-platform-lab-localstack awslocal dynamodb get-item `
  --table-name $table --key '{\"id\":{\"S\":\"prueba-1\"}}'

terraform test
cd ..\lambda; python -m unittest discover -s tests -v; cd ..

cd terraform; terraform destroy -auto-approve
docker compose -f ..\localstack\docker-compose.yml down
```

Notas para Windows con Git Bash: si pasás un nombre que empieza con `/` (por ejemplo un log group como `/aws/lambda/...`) a `docker exec`, Git Bash lo convierte en una ruta de Windows. Anteponé `MSYS_NO_PATHCONV=1` al comando.

La primera vez que se crea la Lambda, LocalStack descarga la imagen del runtime de Python (`public.ecr.aws/lambda/python:3.12`, unos 750 MB). En la prueba local eso hizo que el primer `apply` tardara varios minutos; después queda en caché.

## Qué es emulado y qué cambiaría contra AWS real

El código de los módulos no sabe nada de LocalStack. Todo lo que cambia está en `terraform/providers.tf` y se controla con la variable `use_localstack`:

- `use_localstack = true` (por defecto): credenciales falsas `test`/`test`, endpoints apuntando a `http://localhost:4566`, `s3_use_path_style` y los `skip_*` de validación de credenciales, cuenta y región.
- `use_localstack = false`: sin endpoints ni `skip_*`; el provider usa la cadena normal de credenciales de AWS (variables de entorno, perfil, OIDC).

Para apuntar a AWS real alcanza con `terraform apply -var use_localstack=false` con credenciales válidas. Cosas a tener en cuenta que no son de código sino de cuenta: el nombre del bucket tiene que ser único globalmente, se cobran los recursos que no son gratis (PITR de DynamoDB, alarma, la Lambda al usarse) y para que la Lambda salga a internet desde subredes privadas haría falta una NAT. Eso último no se probó porque en este lab la Lambda no está dentro de la VPC.

## Límites de LocalStack community que aparecieron

- Hay que habilitar `kms` en `SERVICES`: DynamoDB con cifrado (`server_side_encryption`) lo necesita y sin eso `CreateTable` falla con error 500.
- Crear colas SQS con el provider tarda unos 25 segundos cada una en esta máquina (el provider espera que los atributos se propaguen). Es lento pero funciona.
- La primera creación de la Lambda tarda mucho por la descarga de la imagen del runtime (ver arriba). Además LocalStack arranca el contenedor de la Lambda en la primera invocación, así que el primer mensaje tarda más que los siguientes (en la prueba, 12 segundos de punta a punta para el segundo mensaje).
- `logging_config` de la Lambda está simulado: LocalStack avisa que no cambia el comportamiento. Funciona igual porque el log group tiene el nombre por defecto `/aws/lambda/<función>`, el mismo que creamos con Terraform.
- La redrive policy y la DLQ funcionan: un mensaje inválido llegó a la DLQ después de 3 intentos (unos 5 minutos con visibility timeout de 90 segundos) y la alarma pasó a `ALARM`.
- `aws_sqs_queue_redrive_allow_policy` (que restringe qué colas pueden usar la DLQ) se puede crear, pero el `destroy` se cuelga: el provider espera que el atributo desaparezca y LocalStack nunca lo hace. Lo saqué del código. En AWS real conviene sumarlo a la DLQ.
- Algunos tags de la alarma de CloudWatch no se devuelven en `describe`, entonces `terraform plan` puede mostrar una diferencia de `tags_all` en la alarma que no existe en AWS real.
- La VPC, subredes, rutas y security groups se crean y se pueden consultar, pero no hay red real detrás: no se puede probar conectividad.
- La Lambda corre en un contenedor hermano, por eso el compose monta `/var/run/docker.sock`.
- Versión de la imagen fijada en `4.4`. Las etiquetas `latest` más nuevas de LocalStack piden un auth token, por eso no se usan.

## Tests

- `terraform test` (carpeta `terraform/tests/`): `variables.tftest.hcl` comprueba que las validaciones rechazan valores malos, `plan.tftest.hcl` verifica la forma de la red, el nombrado, el versionado y cifrado del bucket y el visibility timeout, y `apply.tftest.hcl` crea todo contra LocalStack, comprueba redrive, GSI, retención, alarma y que la política IAM no use `*`, aplica un segundo cambio de variables y destruye al final.
- `lambda/tests/`: tests unitarios con `unittest` y DynamoDB simulado.
- CI: `.github/workflows/terraform.yml` levanta LocalStack como service container y corre fmt, init, validate, plan, apply, `terraform test`, un smoke test que manda un mensaje SQS y busca el item en DynamoDB, y destruye todo al final.
