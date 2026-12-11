output "web_public_ip" {
  description = "Elastic IP of the web server (point web.<domain> here)"
  value       = aws_eip.web.public_ip
}

output "instance_ids" {
  value = {
    web        = aws_instance.web.id
    controller = aws_instance.controller.id
    monitoring = aws_instance.monitoring.id
  }
}

output "private_ips" {
  value = {
    web        = aws_instance.web.private_ip
    controller = aws_instance.controller.private_ip
    monitoring = aws_instance.monitoring.private_ip
  }
}

output "ssm_commands" {
  value = {
    web        = "aws ssm start-session --target ${aws_instance.web.id} --region ${var.region}"
    controller = "aws ssm start-session --target ${aws_instance.controller.id} --region ${var.region}"
    monitoring = "aws ssm start-session --target ${aws_instance.monitoring.id} --region ${var.region}"
  }
}

output "ecr_repository_url" {
  value = aws_ecr_repository.app.repository_url
}
