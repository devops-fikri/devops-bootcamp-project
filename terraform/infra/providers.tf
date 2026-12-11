terraform {
  required_version = ">= 1.15"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.0"
    }
  }

  # Remote state in the bucket created by terraform/bootstrap
  backend "s3" {
    bucket       = "devops-bootcamp-terraform-fikri"
    key          = "final-project/terraform.tfstate"
    region       = "ap-southeast-1"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project   = "devops-bootcamp-final"
      ManagedBy = "terraform"
    }
  }
}

# Token comes from the CLOUDFLARE_API_TOKEN environment variable, never from code:
#   laptop: scripts/tf.sh loads it from ~/.config/devops-bootcamp/cloudflare_api_token
#   CI:     repository secret CLOUDFLARE_API_TOKEN
provider "cloudflare" {}
