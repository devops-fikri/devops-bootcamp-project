# The Cloudflare items were first created in the dashboard while building; these blocks
# adopted them into Terraform state without recreating anything (terraform >= 1.5).
# IDs are not secrets (zone / record / tunnel identifiers).
import {
  to = cloudflare_zone_setting.ssl
  id = "47039062f6b95ef335c6583c46ad646f/ssl"
}

import {
  to = cloudflare_dns_record.web
  id = "47039062f6b95ef335c6583c46ad646f/cacbf30779352db99269d1aba98c1400"
}

import {
  to = cloudflare_dns_record.docs
  id = "47039062f6b95ef335c6583c46ad646f/a10ff14110b83fac721604a6c432aec9"
}

import {
  to = cloudflare_dns_record.monitoring
  id = "47039062f6b95ef335c6583c46ad646f/af416f7c86a0589d3159fd9908ad8f16"
}

import {
  to = cloudflare_zero_trust_tunnel_cloudflared.monitoring
  id = "99c987d92fd718f94597716fc8197710/f8d172f6-4da9-4910-8c74-0d8d0b0c55d4"
}

import {
  to = cloudflare_zero_trust_tunnel_cloudflared_config.monitoring
  id = "99c987d92fd718f94597716fc8197710/f8d172f6-4da9-4910-8c74-0d8d0b0c55d4"
}
