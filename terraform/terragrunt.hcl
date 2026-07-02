locals {
  env_hcl     = read_terragrunt_config(find_in_parent_folders("env.hcl"))
  environment = local.env_hcl.locals.environment

  project = "REPLACE_ME_PROJECT_NAME" #REPLACE THIS
  team    = "REPLACE_ME_TEAM_NAME"    #REPLACE THIS
  region  = "us-east-1"

  # Apex domain owned by the org, managed in the prod account. Every other env
  # gets its own subzone (<env>.<root_domain>) in its own account.
  root_domain = "REPLACE_ME_ROOT_DOMAIN" #REPLACE THIS (e.g. "example.com")

  # Prod owns the apex zone; every other env owns "<env>.<root_domain>".
  zone_name = local.environment == "prod" ? local.root_domain : "${local.environment}.${local.root_domain}"

  common_tags = {
    project     = local.project
    team        = local.team
    environment = local.environment
  }
}

terraform {
  source = "${get_parent_terragrunt_dir()}/modules/dns"
}

remote_state {
  backend = "s3"
  generate = {
    path      = "backend.tf"
    if_exists = "overwrite_terragrunt"
  }
  config = {
    bucket       = "${local.environment}-infra-tf-state"
    key          = "${local.project}/terraform.tfstate"
    region       = local.region
    use_lockfile = true
    encrypt      = true
  }
}

generate "versions" {
  path      = "versions.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<-EOF
    terraform {
      required_version = ">= 1.10.0"
      required_providers {
        aws = {
          source  = "hashicorp/aws"
          version = "~> 6.0.0"
        }
      }
    }
  EOF
}

generate "provider" {
  path      = "provider.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<-EOF
    provider "aws" {
      region = "${local.region}"
      default_tags {
        tags = ${jsonencode(local.common_tags)}
      }
    }
  EOF
}

# Inputs common to every environment. The derived zone_name flows here so each
# env's Terragrunt config doesn't need to spell it out. Per-env overrides
# (only prod needs one, for the subzone delegations map) go in each env's
# terragrunt.hcl.
inputs = {
  project     = local.project
  environment = local.environment
  zone_name   = local.zone_name
}
