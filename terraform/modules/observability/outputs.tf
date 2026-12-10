output "log_group_name" {
  description = "Nombre del log group."
  value       = aws_cloudwatch_log_group.lambda.name
}

output "log_group_arn" {
  description = "ARN del log group."
  value       = aws_cloudwatch_log_group.lambda.arn
}

output "alarm_name" {
  description = "Nombre de la alarma de la DLQ."
  value       = aws_cloudwatch_metric_alarm.dlq_depth.alarm_name
}

output "log_retention_days" {
  description = "Retencion del log group en dias."
  value       = aws_cloudwatch_log_group.lambda.retention_in_days
}

output "alarm_threshold" {
  description = "Umbral de la alarma de la DLQ."
  value       = aws_cloudwatch_metric_alarm.dlq_depth.threshold
}
