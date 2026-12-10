module "network" {
  source = "./modules/network"

  name_prefix = local.name_prefix
  vpc_cidr    = var.vpc_cidr
}

module "storage" {
  source = "./modules/storage"

  bucket_name = "${local.name_prefix}-artifacts"
}

module "queue" {
  source = "./modules/queue"

  name_prefix        = local.name_prefix
  max_receive_count  = var.max_receive_count
  visibility_timeout = var.lambda_timeout * 6
}

module "data" {
  source = "./modules/data"

  table_name = "${local.name_prefix}-items"
}

module "observability" {
  source = "./modules/observability"

  log_group_name      = "/aws/lambda/${local.name_prefix}-processor"
  log_retention_days  = var.log_retention_days
  dlq_name            = module.queue.dlq_name
  dlq_alarm_threshold = var.dlq_alarm_threshold
}

module "iam" {
  source = "./modules/iam"

  name_prefix   = local.name_prefix
  queue_arn     = module.queue.queue_arn
  table_arn     = module.data.table_arn
  log_group_arn = module.observability.log_group_arn
}

module "compute" {
  source = "./modules/compute"

  function_name  = "${local.name_prefix}-processor"
  role_arn       = module.iam.lambda_role_arn
  source_file    = "${path.root}/../lambda/handler.py"
  queue_arn      = module.queue.queue_arn
  table_name     = module.data.table_name
  timeout        = var.lambda_timeout
  memory_mb      = var.lambda_memory_mb
  log_group_name = module.observability.log_group_name

  depends_on = [module.observability]
}
