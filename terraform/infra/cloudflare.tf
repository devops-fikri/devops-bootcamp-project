# Cloudflare: DNS, SSL mode and the monitoring tunnel, all as code.
# (They were first made by hand in the dashboard, then imported -- see README.)

variable "cloudflare_account_id" {
  description = "Cloudflare account that owns the zone and the tunnel"
  type        = string
  default     = "99c987d92fd718f94597716fc8197710"
}

variable "domain" {
  type    = string
  default = "boyot.my"
}

data "cloudflare_zone" "main" {
  filter = {
    name = var.domain
  }
}

locals {
  zone_id = data.cloudflare_zone.main.zone_id
}

# SSL/TLS mode Flexible: browser <-> Cloudflare HTTPS, Cloudflare <-> web server HTTP :80
resource "cloudflare_zone_setting" "ssl" {
  zone_id    = local.zone_id
  setting_id = "ssl"
  value      = "flexible"
}

# web.boyot.my -> Elastic IP of the web server (proxied). Follows the EIP automatically on rebuild.
resource "cloudflare_dns_record" "web" {
  zone_id = local.zone_id
  name    = "web.${var.domain}"
  type    = "A"
  content = aws_eip.web.public_ip
  proxied = true
  ttl     = 1 # automatic
}

# docs.boyot.my -> GitHub Pages. DNS only, so GitHub can issue the HTTPS certificate.
resource "cloudflare_dns_record" "docs" {
  zone_id = local.zone_id
  name    = "docs.${var.domain}"
  type    = "CNAME"
  content = "devops-fikri.github.io"
  proxied = false
  ttl     = 1
}

# ---------- Cloudflare Tunnel for Grafana (monitoring server has no public IP) ----------
resource "cloudflare_zero_trust_tunnel_cloudflared" "monitoring" {
  account_id = var.cloudflare_account_id
  name       = "devops-final-monitoring"
  config_src = "cloudflare" # routes are managed here (remotely), cloudflared just runs with a token
}

resource "cloudflare_zero_trust_tunnel_cloudflared_config" "monitoring" {
  account_id = var.cloudflare_account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.monitoring.id
  config = {
    ingress = [
      {
        hostname = "monitoring.${var.domain}"
        service  = "http://grafana:3000" # Grafana container on the same Docker network
      },
      {
        service = "http_status:404" # anything else
      },
    ]
  }
}

resource "cloudflare_dns_record" "monitoring" {
  zone_id = local.zone_id
  name    = "monitoring.${var.domain}"
  type    = "CNAME"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.monitoring.id}.cfargotunnel.com"
  proxied = true
  ttl     = 1
}

output "app_url" {
  value = "https://${cloudflare_dns_record.web.name}"
}

output "monitoring_url" {
  value = "https://${cloudflare_dns_record.monitoring.name}"
}
