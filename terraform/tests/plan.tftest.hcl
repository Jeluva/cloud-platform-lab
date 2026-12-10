# Assertions que se pueden evaluar en el plan (valores conocidos antes de aplicar).
variables {
  project     = "tfplan"
  environment = "dev"
}

run "network_shape" {
  command = plan

  assert {
    condition     = length(module.network.public_subnet_cidrs) == 2 && length(module.network.private_subnet_cidrs) == 2
    error_message = "Tiene que haber 2 subredes publicas y 2 privadas."
  }

  assert {
    condition     = module.network.public_subnet_cidrs == ["10.20.0.0/24", "10.20.1.0/24"] && module.network.private_subnet_cidrs == ["10.20.10.0/24", "10.20.11.0/24"]
    error_message = "Los CIDR de las subredes no salen del cidrsubnet esperado."
  }

  assert {
    condition     = length(distinct(module.network.public_subnet_azs)) == 2 && length(distinct(module.network.private_subnet_azs)) == 2
    error_message = "Las subredes tienen que repartirse en 2 AZs distintas."
  }
}

run "naming" {
  command = plan

  assert {
    condition     = local.name_prefix == "tfplan-dev" && local.tags["ManagedBy"] == "terraform" && local.tags["Environment"] == "dev"
    error_message = "El prefijo y los tags base tienen que salir de project y environment."
  }
}

run "data_storage_and_queue_settings" {
  command = plan

  variables {
    lambda_timeout = 20
  }

  assert {
    condition     = module.data.billing_mode == "PAY_PER_REQUEST"
    error_message = "La tabla tiene que ser on-demand."
  }

  assert {
    condition     = module.storage.versioning_status == "Enabled" && module.storage.sse_algorithm == "AES256"
    error_message = "El bucket tiene que tener versionado y cifrado."
  }

  assert {
    condition     = module.storage.public_access_blocked
    error_message = "El bucket tiene que bloquear todo acceso publico."
  }

  assert {
    condition     = module.queue.visibility_timeout == 120
    error_message = "El visibility timeout de la cola tiene que ser 6 veces el timeout de la Lambda (20 * 6)."
  }
}
