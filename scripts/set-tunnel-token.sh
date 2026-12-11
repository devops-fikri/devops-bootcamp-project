#!/usr/bin/env bash
# Save the Cloudflare Tunnel token on the Ansible controller (never in git, never on screen).
# Get it from: Cloudflare dashboard -> Networking -> Tunnels -> devops-final-monitoring
#              -> Overview -> "Tunnel token" (copy button).
# Usage:  scripts/set-tunnel-token.sh     then paste the token and press Enter.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SSH="ssh -F $ROOT/scripts/ssh_config"

read -r -s -p "Paste Cloudflare Tunnel token (hidden): " TOKEN
echo
# Accept a pasted full install command too (Windows/Debian/Docker variants):
# keep only the token itself, which always starts with "eyJ"
TOKEN="$(printf '%s' "$TOKEN" | grep -oE 'eyJ[A-Za-z0-9_=-]+' | tail -n 1 || true)"

if [[ ! "$TOKEN" =~ ^eyJ[A-Za-z0-9_=-]+$ ]]; then
  echo "That doesn't look like a tunnel token (should start with eyJ). Nothing saved." >&2
  exit 1
fi

# Token goes over stdin, so it never appears in a command line or shell history
printf '%s' "$TOKEN" | $SSH devops-ansible-controller \
  'umask 077 && mkdir -p ~/ansible/.secrets && cat > ~/ansible/.secrets/tunnel_token && echo "Saved on controller: $(wc -c < ~/ansible/.secrets/tunnel_token) characters"'
