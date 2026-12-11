data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }
}

# Key the Ansible controller uses to SSH into web + monitoring
resource "aws_key_pair" "ansible" {
  key_name   = "devops-final-ansible"
  public_key = file(pathexpand(var.ssh_public_key_path))
}

locals {
  common_instance = {
    ami      = data.aws_ami.ubuntu.id
    key_name = aws_key_pair.ansible.key_name
  }
}

# ---------- Web server (public) ----------
resource "aws_instance" "web" {
  ami                    = local.common_instance.ami
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.public.id
  private_ip             = var.web_private_ip
  vpc_security_group_ids = [aws_security_group.public.id]
  iam_instance_profile   = aws_iam_instance_profile.server["web"].name
  key_name               = local.common_instance.key_name

  metadata_options {
    http_tokens                 = "required" # IMDSv2 only
    http_put_response_hop_limit = 2          # lets containers reach instance role creds
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = 16
  }

  tags = { Name = "devops-web-server" }

  # A newer Ubuntu image must not rebuild a running server; new servers get the newest one
  lifecycle {
    ignore_changes = [ami]
  }
}

resource "aws_eip" "web" {
  domain   = "vpc"
  instance = aws_instance.web.id
  tags     = { Name = "devops-web-eip" }

  depends_on = [aws_internet_gateway.igw]
}

# ---------- Ansible controller (private) ----------
resource "aws_instance" "controller" {
  ami                    = local.common_instance.ami
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.private.id
  private_ip             = var.controller_private_ip
  vpc_security_group_ids = [aws_security_group.private.id]
  iam_instance_profile   = aws_iam_instance_profile.server["controller"].name
  key_name               = local.common_instance.key_name
  user_data              = file("${path.module}/userdata-controller.sh")

  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = 16
  }

  tags = { Name = "devops-ansible-controller" }

  lifecycle {
    ignore_changes = [ami]
  }

  # Needs the NAT gateway to install Ansible on first boot
  depends_on = [aws_route_table_association.private, aws_nat_gateway.ngw]
}

# ---------- Monitoring server (private) ----------
resource "aws_instance" "monitoring" {
  ami                    = local.common_instance.ami
  instance_type          = var.monitoring_instance_type
  subnet_id              = aws_subnet.private.id
  private_ip             = var.monitoring_private_ip
  vpc_security_group_ids = [aws_security_group.private.id]
  iam_instance_profile   = aws_iam_instance_profile.server["monitoring"].name
  key_name               = local.common_instance.key_name

  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = 20
  }

  tags = { Name = "devops-monitoring-server" }

  lifecycle {
    ignore_changes = [ami]
  }

  depends_on = [aws_route_table_association.private, aws_nat_gateway.ngw]
}
