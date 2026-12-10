# Con use_localstack = true todo apunta a LocalStack con credenciales de mentira.
# Con use_localstack = false el provider usa la cadena normal de credenciales de AWS
# (variables de entorno, perfil, OIDC...) y los endpoints por defecto.
locals {
  localstack_services = [
    "cloudwatch", "dynamodb", "ec2", "iam", "lambda", "logs", "s3", "sqs", "sts",
  ]
}

provider "aws" {
  region = var.aws_region

  access_key = var.use_localstack ? "test" : null
  secret_key = var.use_localstack ? "test" : null

  skip_credentials_validation = var.use_localstack
  skip_metadata_api_check     = var.use_localstack
  skip_requesting_account_id  = var.use_localstack
  skip_region_validation      = var.use_localstack
  s3_use_path_style           = var.use_localstack

  dynamic "endpoints" {
    for_each = var.use_localstack ? [1] : []
    content {
      cloudwatch = var.localstack_endpoint
      dynamodb   = var.localstack_endpoint
      ec2        = var.localstack_endpoint
      iam        = var.localstack_endpoint
      lambda     = var.localstack_endpoint
      logs       = var.localstack_endpoint
      s3         = var.localstack_endpoint
      sqs        = var.localstack_endpoint
      sts        = var.localstack_endpoint
    }
  }

  default_tags {
    tags = local.tags
  }
}
