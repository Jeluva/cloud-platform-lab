output "function_name" {
  description = "Nombre de la Lambda."
  value       = aws_lambda_function.processor.function_name
}

output "function_arn" {
  description = "ARN de la Lambda."
  value       = aws_lambda_function.processor.arn
}
