# ---------- Public SG: web server ----------
resource "aws_security_group" "public" {
  name        = "devops-public-sg"
  description = "Web server: HTTP from anywhere, node_exporter from monitoring, SSH from VPC"
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "devops-public-sg" }
}

resource "aws_vpc_security_group_ingress_rule" "public_http" {
  security_group_id = aws_security_group.public.id
  description       = "HTTP from anywhere"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
}

resource "aws_vpc_security_group_ingress_rule" "public_node_exporter" {
  security_group_id = aws_security_group.public.id
  description       = "node_exporter from monitoring server only"
  cidr_ipv4         = "${var.monitoring_private_ip}/32"
  ip_protocol       = "tcp"
  from_port         = 9100
  to_port           = 9100
}

# No port 22 (bonus "Ansible without port 22"): Ansible reaches this server through
# AWS SSM (see ansible-ssm.tf). The SG description still says SSH because changing
# a description forces AWS to replace the whole security group.

resource "aws_vpc_security_group_egress_rule" "public_all" {
  security_group_id = aws_security_group.public.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

# ---------- Private SG: controller + monitoring ----------
resource "aws_security_group" "private" {
  name        = "devops-private-sg"
  description = "Private servers: SSH from VPC only"
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "devops-private-sg" }
}

# No inbound rules at all: the controller and monitoring server are reached only through
# AWS SSM (outbound HTTPS from the SSM agent), and Grafana only through the Cloudflare Tunnel.

resource "aws_vpc_security_group_egress_rule" "private_all" {
  security_group_id = aws_security_group.private.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}
