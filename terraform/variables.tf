variable "use_localstack" {
  description = "Si es true apunta a LocalStack; si es false usa AWS real con las credenciales del entorno."
  type        = bool
  default     = true
}

variable "localstack_endpoint" {
  description = "URL de LocalStack (solo se usa si use_localstack = true)."
  type        = string
  default     = "http://localhost:4566"
}

variable "aws_region" {
  description = "Region de AWS."
  type        = string
  default     = "us-east-1"
}

variable "project" {
  description = "Nombre del proyecto, se usa como prefijo de los recursos."
  type        = string
  default     = "cloudlab"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,20}$", var.project))
    error_message = "project debe tener entre 3 y 21 caracteres: minusculas, numeros y guiones, empezando con letra."
  }
}

variable "environment" {
  description = "Entorno de despliegue."
  type        = string
  default     = "dev"

  validation {
    condition     = contains(["dev", "stage", "prod"], var.environment)
    error_message = "environment debe ser dev, stage o prod."
  }
}

variable "vpc_cidr" {
  description = "CIDR de la VPC. Se parte en 4 subredes /24 (2 publicas y 2 privadas)."
  type        = string
  default     = "10.20.0.0/16"

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0)) && tonumber(split("/", var.vpc_cidr)[1]) <= 22
    error_message = "vpc_cidr debe ser un CIDR valido con mascara /22 o mas grande."
  }
}

variable "lambda_timeout" {
  description = "Timeout de la Lambda en segundos."
  type        = number
  default     = 15

  validation {
    condition     = var.lambda_timeout >= 1 && var.lambda_timeout <= 300
    error_message = "lambda_timeout debe estar entre 1 y 300 segundos."
  }
}

variable "lambda_memory_mb" {
  description = "Memoria de la Lambda en MB."
  type        = number
  default     = 128

  validation {
    condition     = var.lambda_memory_mb >= 128 && var.lambda_memory_mb <= 1024
    error_message = "lambda_memory_mb debe estar entre 128 y 1024."
  }
}

variable "log_retention_days" {
  description = "Dias de retencion del log group de la Lambda."
  type        = number
  default     = 14

  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 180, 365], var.log_retention_days)
    error_message = "log_retention_days debe ser uno de los valores que acepta CloudWatch (1, 3, 5, 7, 14, 30, 60, 90, 180, 365)."
  }
}

variable "max_receive_count" {
  description = "Cuantas veces se reintenta un mensaje antes de mandarlo a la DLQ."
  type        = number
  default     = 3

  validation {
    condition     = var.max_receive_count >= 1 && var.max_receive_count <= 10
    error_message = "max_receive_count debe estar entre 1 y 10."
  }
}

variable "dlq_alarm_threshold" {
  description = "Cantidad de mensajes visibles en la DLQ a partir de la cual salta la alarma."
  type        = number
  default     = 1

  validation {
    condition     = var.dlq_alarm_threshold >= 1
    error_message = "dlq_alarm_threshold debe ser al menos 1."
  }
}

variable "extra_tags" {
  description = "Tags adicionales para todos los recursos."
  type        = map(string)
  default     = {}
}
