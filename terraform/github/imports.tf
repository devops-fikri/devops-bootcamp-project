# These settings were first made with `gh` while building; these blocks adopted them
# into Terraform state without recreating anything (terraform >= 1.5 import blocks).
import {
  to = github_repository.project
  id = "devops-bootcamp-project"
}

import {
  to = github_repository_pages.docs
  id = "devops-bootcamp-project"
}

import {
  to = github_branch_protection.main
  id = "devops-bootcamp-project:main"
}

import {
  to = github_actions_variable.aws_role_arn
  id = "devops-bootcamp-project:AWS_ROLE_ARN"
}

import {
  to = github_actions_variable.aws_plan_role_arn
  id = "devops-bootcamp-project:AWS_PLAN_ROLE_ARN"
}

import {
  to = github_actions_variable.ssh_public_key
  id = "devops-bootcamp-project:SSH_PUBLIC_KEY"
}
