output "vpc_id" {
  description = "ID de la VPC."
  value       = module.network.vpc_id
}

output "public_subnet_ids" {
  description = "IDs de las subredes publicas."
  value       = module.network.public_subnet_ids
}

output "private_subnet_ids" {
  description = "IDs de las subredes privadas."
  value       = module.network.private_subnet_ids
}

output "bucket_name" {
  description = "Bucket S3 de artefactos."
  value       = module.storage.bucket_name
}

output "queue_url" {
  description = "URL de la cola SQS principal."
  value       = module.queue.queue_url
}

output "dlq_url" {
  description = "URL de la dead-letter queue."
  value       = module.queue.dlq_url
}

output "table_name" {
  description = "Nombre de la tabla DynamoDB."
  value       = module.data.table_name
}

output "lambda_function_name" {
  description = "Nombre de la Lambda procesadora."
  value       = module.compute.function_name
}

output "log_group_name" {
  description = "Log group de la Lambda."
  value       = module.observability.log_group_name
}

output "dlq_alarm_name" {
  description = "Nombre de la alarma de profundidad de la DLQ."
  value       = module.observability.alarm_name
}
