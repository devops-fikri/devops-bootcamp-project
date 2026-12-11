# GitHub Actions -> AWS without stored access keys (OIDC).
# The role can only be assumed by workflows on the main branch of this repo,
# and it can only: push to our ECR repo, and ask the Ansible controller (via SSM)
# to run the web playbook, which pulls the new image onto the web server.

variable "github_repo" {
  description = "owner/name of the GitHub repo allowed to assume the CI role"
  type        = string
  default     = "devops-fikri/devops-bootcamp-project"
}

# GitHub's immutable subject format: owner@<owner id>/repo@<repo id>
# (from: gh api repos/<owner>/<repo>/actions/oidc/customization/sub)
variable "github_repo_immutable" {
  description = "Immutable OIDC subject prefix of the repo (without the leading repo:)"
  type        = string
  default     = "devops-fikri@323428705/devops-bootcamp-project@1492367438"
}

locals {
  # main branch jobs, and the deploy job that runs in the "production" environment
  github_subjects = flatten([
    for repo in [var.github_repo, var.github_repo_immutable] : [
      "repo:${repo}:ref:refs/heads/main",
      "repo:${repo}:environment:production",
    ]
  ])
}

resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

data "aws_iam_policy_document" "github_assume" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = local.github_subjects
    }
  }
}

resource "aws_iam_role" "github_actions" {
  name               = "devops-github-actions-role"
  assume_role_policy = data.aws_iam_policy_document.github_assume.json
}

data "aws_iam_policy_document" "github_actions" {
  # docker login to ECR (this action has no resource-level scoping)
  statement {
    sid       = "EcrLogin"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  # push/pull only our app repository
  statement {
    sid = "EcrPushAppRepo"
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:BatchGetImage",
      "ecr:CompleteLayerUpload",
      "ecr:DescribeImages",
      "ecr:GetDownloadUrlForLayer",
      "ecr:InitiateLayerUpload",
      "ecr:PutImage",
      "ecr:UploadLayerPart",
    ]
    resources = [aws_ecr_repository.app.arn]
  }

  # run the deploy command only on the Ansible controller, only with AWS-RunShellScript
  statement {
    sid     = "SsmRunAnsibleOnController"
    actions = ["ssm:SendCommand"]
    resources = [
      aws_instance.controller.arn,
      "arn:aws:ssm:${var.region}::document/AWS-RunShellScript",
    ]
  }

  # read the result of the deploy command
  statement {
    sid       = "SsmReadCommandResult"
    actions   = ["ssm:GetCommandInvocation", "ssm:ListCommandInvocations"]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "github_actions" {
  name   = "devops-github-actions-policy"
  role   = aws_iam_role.github_actions.id
  policy = data.aws_iam_policy_document.github_actions.json
}

output "github_actions_role_arn" {
  description = "Set as repository variable AWS_ROLE_ARN"
  value       = aws_iam_role.github_actions.arn
}

# ---------------------------------------------------------------------------
# Plan gate: pull requests run `terraform plan` with a READ-ONLY role.
# A PR can show what would change, but can never change anything.
# (PRs from forks get no OIDC token, so outsiders cannot use this role.)
# ---------------------------------------------------------------------------
data "aws_iam_policy_document" "github_plan_assume" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = [for repo in [var.github_repo, var.github_repo_immutable] : "repo:${repo}:pull_request"]
    }
  }
}

resource "aws_iam_role" "github_plan" {
  name               = "devops-github-plan-role"
  assume_role_policy = data.aws_iam_policy_document.github_plan_assume.json
}

# read every resource terraform refreshes, and read the state file in S3
resource "aws_iam_role_policy_attachment" "github_plan_readonly" {
  role       = aws_iam_role.github_plan.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

output "github_plan_role_arn" {
  description = "Set as repository variable AWS_PLAN_ROLE_ARN"
  value       = aws_iam_role.github_plan.arn
}

