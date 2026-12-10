# Crea todo contra LocalStack, verifica el estado real y destruye al terminar.
# Usa otro project para no chocar con un `terraform apply` hecho a mano.
variables {
  project     = "tftest"
  environment = "dev"
}

run "deploy" {
  command = apply

  assert {
    condition     = module.data.gsi_name == "status-created_at-index"
    error_message = "Falta el GSI por status y created_at."
  }

  assert {
    condition     = jsondecode(module.queue.redrive_policy).maxReceiveCount == 3 && jsondecode(module.queue.redrive_policy).deadLetterTargetArn == module.queue.dlq_arn
    error_message = "La cola principal tiene que redirigir a la DLQ despues de 3 intentos."
  }

  assert {
    condition     = module.observability.log_retention_days == 14
    error_message = "El log group tiene que tener 14 dias de retencion por defecto."
  }

  assert {
    condition     = module.observability.alarm_threshold == 1 && module.observability.alarm_name == "tftest-dev-events-dlq-not-empty"
    error_message = "La alarma de la DLQ no esta bien configurada."
  }

  assert {
    condition     = alltrue([for s in jsondecode(module.iam.lambda_policy_json).Statement : !contains(flatten([s.Action]), "*") && !contains(flatten([s.Resource]), "*")])
    error_message = "La politica de la Lambda no puede usar '*' ni en acciones ni en recursos."
  }

  assert {
    condition     = output.lambda_function_name == "tftest-dev-processor"
    error_message = "El nombre de la Lambda tiene que salir del prefijo."
  }
}

run "bigger_retention_is_applied" {
  command = apply

  variables {
    log_retention_days  = 30
    dlq_alarm_threshold = 5
  }

  assert {
    condition     = module.observability.log_retention_days == 30 && module.observability.alarm_threshold == 5
    error_message = "Los cambios de retencion y umbral no se aplicaron."
  }
}
