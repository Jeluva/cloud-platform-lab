output "queue_arn" {
  description = "ARN de la cola principal."
  value       = aws_sqs_queue.main.arn
}

output "queue_url" {
  description = "URL de la cola principal."
  value       = aws_sqs_queue.main.url
}

output "dlq_arn" {
  description = "ARN de la DLQ."
  value       = aws_sqs_queue.dlq.arn
}

output "dlq_url" {
  description = "URL de la DLQ."
  value       = aws_sqs_queue.dlq.url
}

output "dlq_name" {
  description = "Nombre de la DLQ."
  value       = aws_sqs_queue.dlq.name
}

output "redrive_policy" {
  description = "Redrive policy (JSON) de la cola principal."
  value       = aws_sqs_queue.main.redrive_policy
}

output "visibility_timeout" {
  description = "Visibility timeout de la cola principal en segundos."
  value       = aws_sqs_queue.main.visibility_timeout_seconds
}
