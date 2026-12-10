variable "name_prefix" {
  description = "Prefijo para los nombres."
  type        = string
}

variable "max_receive_count" {
  description = "Intentos antes de mandar el mensaje a la DLQ."
  type        = number
}

variable "visibility_timeout" {
  description = "Visibility timeout en segundos (AWS recomienda al menos 6 veces el timeout de la Lambda)."
  type        = number
}
