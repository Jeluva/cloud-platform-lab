output "table_name" {
  description = "Nombre de la tabla."
  value       = aws_dynamodb_table.items.name
}

output "table_arn" {
  description = "ARN de la tabla."
  value       = aws_dynamodb_table.items.arn
}

output "gsi_name" {
  description = "Nombre del indice secundario global."
  value       = one([for g in aws_dynamodb_table.items.global_secondary_index : g.name])
}

output "billing_mode" {
  description = "Modo de facturacion de la tabla."
  value       = aws_dynamodb_table.items.billing_mode
}
