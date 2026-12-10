output "lambda_role_arn" {
  description = "ARN del rol de la Lambda."
  value       = aws_iam_role.lambda.arn
}

output "lambda_policy_json" {
  description = "Documento de la politica de la Lambda (util para tests)."
  value       = data.aws_iam_policy_document.lambda.json
}
