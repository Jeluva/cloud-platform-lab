# Valida las reglas de las variables sin crear nada (solo plan).
run "rejects_unknown_environment" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "rejects_bad_project_name" {
  command = plan

  variables {
    project = "Bad_Name"
  }

  expect_failures = [var.project]
}

run "rejects_overlapping_small_vpc" {
  command = plan

  variables {
    vpc_cidr = "10.0.0.0/28"
  }

  expect_failures = [var.vpc_cidr]
}

run "rejects_invalid_log_retention" {
  command = plan

  variables {
    log_retention_days = 10
  }

  expect_failures = [var.log_retention_days]
}

run "rejects_lambda_timeout_over_limit" {
  command = plan

  variables {
    lambda_timeout = 900
  }

  expect_failures = [var.lambda_timeout]
}
