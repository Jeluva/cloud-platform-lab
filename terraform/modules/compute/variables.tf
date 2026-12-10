variable "function_name" {
  description = "Nombre de la Lambda."
  type        = string
}

variable "role_arn" {
  description = "ARN del rol de ejecucion."
  type        = string
}

variable "source_file" {
  description = "Ruta al handler.py que se empaqueta."
  type        = string
}

variable "queue_arn" {
  description = "ARN de la cola que dispara la Lambda."
  type        = string
}

variable "table_name" {
  description = "Tabla DynamoDB donde se escribe."
  type        = string
}

variable "timeout" {
  description = "Timeout en segundos."
  type        = number
}

variable "memory_mb" {
  description = "Memoria en MB."
  type        = number
}

variable "log_group_name" {
  description = "Log group que usa la Lambda."
  type        = string
}
