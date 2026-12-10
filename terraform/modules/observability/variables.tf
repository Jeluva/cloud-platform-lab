variable "log_group_name" {
  description = "Nombre del log group de la Lambda."
  type        = string
}

variable "log_retention_days" {
  description = "Dias de retencion de logs."
  type        = number
}

variable "dlq_name" {
  description = "Nombre de la DLQ a monitorear."
  type        = string
}

variable "dlq_alarm_threshold" {
  description = "Mensajes visibles en la DLQ que disparan la alarma."
  type        = number
}
