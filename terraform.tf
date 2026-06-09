terraform {
  cloud {
    organization = "wgf"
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
      version = "~> 2.0"
    }
  }

  required_version = ">= 1.2"
}

provider "aws" {
  region = var.aws_region
}
