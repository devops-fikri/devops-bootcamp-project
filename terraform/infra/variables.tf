variable "name" {
  description = "Your name, used in resource names"
  type        = string
  default     = "fikri"
}

variable "region" {
  description = "AWS region"
  type        = string
  default     = "ap-southeast-1"
}

variable "az" {
  description = "Availability zone for both subnets"
  type        = string
  default     = "ap-southeast-1a"
}

variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/24"
}

variable "public_subnet_cidr" {
  type    = string
  default = "10.0.0.0/25"
}

variable "private_subnet_cidr" {
  type    = string
  default = "10.0.0.128/25"
}

variable "web_private_ip" {
  type    = string
  default = "10.0.0.5"
}

variable "controller_private_ip" {
  type    = string
  default = "10.0.0.135"
}

variable "monitoring_private_ip" {
  type    = string
  default = "10.0.0.136"
}

variable "instance_type" {
  description = "Instance type for web server and Ansible controller"
  type        = string
  default     = "t3.micro"
}

variable "monitoring_instance_type" {
  description = "Prometheus + Grafana + cloudflared need more than 1 GB RAM"
  type        = string
  default     = "t3.small"
}

variable "ssh_public_key_path" {
  description = "Public key that the Ansible controller uses to SSH into the targets"
  type        = string
  default     = "~/.ssh/devops-final.pub"
}
