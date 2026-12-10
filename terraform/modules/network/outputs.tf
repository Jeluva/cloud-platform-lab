output "vpc_id" {
  description = "ID de la VPC."
  value       = aws_vpc.this.id
}

output "public_subnet_ids" {
  description = "IDs de las subredes publicas."
  value       = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  description = "IDs de las subredes privadas."
  value       = aws_subnet.private[*].id
}

output "security_group_id" {
  description = "ID del security group de la aplicacion."
  value       = aws_security_group.app.id
}

output "public_subnet_cidrs" {
  description = "CIDR de las subredes publicas."
  value       = aws_subnet.public[*].cidr_block
}

output "private_subnet_cidrs" {
  description = "CIDR de las subredes privadas."
  value       = aws_subnet.private[*].cidr_block
}

output "public_subnet_azs" {
  description = "AZ de cada subred publica."
  value       = aws_subnet.public[*].availability_zone
}

output "private_subnet_azs" {
  description = "AZ de cada subred privada."
  value       = aws_subnet.private[*].availability_zone
}
