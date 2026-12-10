variable "name_prefix" {
  description = "Prefijo para los nombres."
  type        = string
}

variable "queue_arn" {
  description = "ARN de la cola que consume la Lambda."
  type        = string
}

variable "table_arn" {
  description = "ARN de la tabla donde escribe la Lambda."
  type        = string
}

variable "log_group_arn" {
  description = "ARN del log group donde escribe la Lambda."
  type        = string
}
