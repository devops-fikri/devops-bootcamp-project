output "state_bucket" {
  description = "Use this as the bucket in terraform/infra backend block"
  value       = aws_s3_bucket.state.bucket
}
