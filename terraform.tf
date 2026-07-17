terraform {
  cloud {
    # Replace with your own HCP Terraform organization before `terraform init`.
    organization = "change-to-your-org"
    workspaces {
      project = "aws"
      name    = "terraform-aws-sg-realtime-compliance-guardrail"
    }
  }

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.7"
    }
  }

  required_version = ">= 1.12"
}

provider "aws" {
  region = var.aws_region
}
