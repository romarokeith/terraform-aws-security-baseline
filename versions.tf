# ------------------------------------------------------------------------------
# versions.tf
# Pins the Terraform CLI version and provider versions used by this project.
# Provider pinning prevents future provider upgrades from silently changing
# resource behavior in your environment.
# ------------------------------------------------------------------------------

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.5"
    }
  }
}
