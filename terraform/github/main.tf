# GitHub repository settings as code: the repo, GitHub Pages (custom domain),
# branch protection (plan gate) and the Actions variables the workflows use.
# Run from the laptop with your own gh login (repo admin):  TF_DIR=github scripts/tf.sh apply
# (Kept apart from terraform/infra so the PR plan gate never needs a GitHub admin token.)

terraform {
  required_version = ">= 1.15"
  required_providers {
    github = {
      source  = "integrations/github"
      version = "~> 6.0"
    }
  }

  backend "s3" {
    bucket       = "devops-bootcamp-terraform-fikri"
    key          = "final-project/github.tfstate"
    region       = "ap-southeast-1"
    encrypt      = true
    use_lockfile = true
  }
}

provider "github" {
  owner = var.owner # token from GITHUB_TOKEN (scripts/tf.sh uses `gh auth token`)
}

variable "owner" {
  type    = string
  default = "devops-fikri"
}

variable "repo" {
  type    = string
  default = "devops-bootcamp-project"
}

variable "ssh_public_key_path" {
  description = "Public key that terraform/infra registers; the PR plan needs a copy"
  type        = string
  default     = "~/.ssh/devops-final.pub"
}

# role ARNs come straight from the infra state, so they can never drift
data "terraform_remote_state" "infra" {
  backend = "s3"
  config = {
    bucket = "devops-bootcamp-terraform-fikri"
    key    = "final-project/terraform.tfstate"
    region = "ap-southeast-1"
  }
}

resource "github_repository" "project" {
  name         = var.repo
  description  = "DevOps Bootcamp final project: Terraform + Ansible + Docker + Prometheus/Grafana + Cloudflare on AWS"
  homepage_url = "https://docs.boyot.my"
  visibility   = "public"

  has_issues   = true
  has_projects = true
  has_wiki     = true

  lifecycle {
    prevent_destroy = true
  }
}

# Docs site: built by .github/workflows/pages.yml, served on docs.boyot.my with HTTPS
# (the docs CNAME record itself is in terraform/infra/cloudflare.tf)
resource "github_repository_pages" "docs" {
  repository     = github_repository.project.name
  build_type     = "workflow"
  cname          = "docs.boyot.my"
  https_enforced = true
}

# Plan gate: a PR into main must pass the plan and lint checks before it can merge
resource "github_branch_protection" "main" {
  repository_id    = github_repository.project.node_id
  pattern          = "main"
  enforce_admins   = false
  allows_deletions = false

  required_status_checks {
    strict   = false
    contexts = ["Terraform plan", "Terraform fmt + validate", "YAML + shell lint", "App pre-flight check"]
  }

  required_pull_request_reviews {
    required_approving_review_count = 0
  }
}

resource "github_actions_variable" "aws_role_arn" {
  repository    = github_repository.project.name
  variable_name = "AWS_ROLE_ARN"
  value         = data.terraform_remote_state.infra.outputs.github_actions_role_arn
}

resource "github_actions_variable" "aws_plan_role_arn" {
  repository    = github_repository.project.name
  variable_name = "AWS_PLAN_ROLE_ARN"
  value         = data.terraform_remote_state.infra.outputs.github_plan_role_arn
}

resource "github_actions_variable" "ssh_public_key" {
  repository    = github_repository.project.name
  variable_name = "SSH_PUBLIC_KEY"
  value         = trimspace(file(pathexpand(var.ssh_public_key_path)))
}
