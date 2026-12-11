# One role per server, each with only what that server needs.
# All three get SSM (the only way into the private servers).
# Only the web server can pull images from ECR.

locals {
  roles = {
    web        = ["arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore", "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"]
    controller = ["arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"]
    monitoring = ["arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"]
  }

  role_policy_pairs = flatten([
    for role, policies in local.roles : [
      for policy in policies : { role = role, policy = policy }
    ]
  ])
}

data "aws_iam_policy_document" "ec2_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "server" {
  for_each           = local.roles
  name               = "devops-${each.key}-role"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

resource "aws_iam_role_policy_attachment" "server" {
  for_each   = { for p in local.role_policy_pairs : "${p.role}-${basename(p.policy)}" => p }
  role       = aws_iam_role.server[each.value.role].name
  policy_arn = each.value.policy
}

resource "aws_iam_instance_profile" "server" {
  for_each = local.roles
  name     = "devops-${each.key}-profile"
  role     = aws_iam_role.server[each.key].name
}
