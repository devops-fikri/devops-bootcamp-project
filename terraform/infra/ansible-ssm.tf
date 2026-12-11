# Ansible without port 22: the controller reaches the web and monitoring servers
# through AWS Systems Manager (community.aws.aws_ssm connection plugin), not SSH.
#
# - Sessions go controller -> SSM API -> SSM agent on the target (outbound HTTPS only),
#   so the security groups need NO inbound port 22.
# - The plugin moves module files through this S3 bucket using short-lived presigned
#   URLs, so only the controller needs S3 access; objects expire after a day.

data "aws_caller_identity" "current" {}

resource "aws_s3_bucket" "ansible_ssm" {
  bucket        = "devops-bootcamp-ansible-ssm-${var.name}"
  force_destroy = true # only temporary transfer files live here
}

resource "aws_s3_bucket_public_access_block" "ansible_ssm" {
  bucket                  = aws_s3_bucket.ansible_ssm.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "ansible_ssm" {
  bucket = aws_s3_bucket.ansible_ssm.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "ansible_ssm" {
  bucket = aws_s3_bucket.ansible_ssm.id
  rule {
    id     = "expire-transfer-files"
    status = "Enabled"
    filter {}
    expiration {
      days = 1
    }
  }
}

# Extra permissions for the controller role only (least privilege: the targets get nothing new)
data "aws_iam_policy_document" "controller_ansible_ssm" {
  # open SSM shell sessions only to the two Ansible targets
  statement {
    sid     = "StartSessionOnTargets"
    actions = ["ssm:StartSession"]
    resources = [
      aws_instance.web.arn,
      aws_instance.monitoring.arn,
      "arn:aws:ssm:${var.region}:${data.aws_caller_identity.current.account_id}:document/SSM-SessionManagerRunShell",
    ]
  }

  statement {
    sid       = "ManageOwnSessions"
    actions   = ["ssm:TerminateSession", "ssm:ResumeSession"]
    resources = ["arn:aws:ssm:${var.region}:${data.aws_caller_identity.current.account_id}:session/*"]
  }

  # dynamic inventory (amazon.aws.aws_ec2) finds the targets by their Name tag
  statement {
    sid       = "DiscoverInstances"
    actions   = ["ec2:DescribeInstances"]
    resources = ["*"]
  }

  statement {
    sid       = "TransferBucket"
    actions   = ["s3:ListBucket", "s3:GetBucketLocation"]
    resources = [aws_s3_bucket.ansible_ssm.arn]
  }

  statement {
    sid       = "TransferObjects"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["${aws_s3_bucket.ansible_ssm.arn}/*"]
  }
}

resource "aws_iam_role_policy" "controller_ansible_ssm" {
  name   = "devops-controller-ansible-ssm"
  role   = aws_iam_role.server["controller"].id
  policy = data.aws_iam_policy_document.controller_ansible_ssm.json
}

output "ansible_ssm_bucket" {
  description = "S3 bucket the aws_ssm connection plugin uses for file transfer"
  value       = aws_s3_bucket.ansible_ssm.bucket
}
