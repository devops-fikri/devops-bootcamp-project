#!/usr/bin/env bash
# Store the Cloudflare API token for Terraform WITHOUT putting it in code, git or chat:
#   1. laptop:  ~/.config/devops-bootcamp/cloudflare_api_token  (mode 600, used by scripts/tf.sh)
#   2. GitHub:  repository secret CLOUDFLARE_API_TOKEN           (used by the PR plan gate)
# Usage: scripts/set-cloudflare-token.sh   (then paste the token at the hidden prompt)
set -euo pipefail

REPO=devops-fikri/devops-bootcamp-project
DIR="$HOME/.config/devops-bootcamp"
FILE="$DIR/cloudflare_api_token"

read -rsp "Paste the Cloudflare API token (input hidden), then Enter: " TOKEN
echo
TOKEN="$(printf '%s' "$TOKEN" | tr -d '[:space:]')"
[ -n "$TOKEN" ] || { echo "No token entered."; exit 1; }

echo ">> Checking the token with Cloudflare"
# token goes to curl on stdin, not on the command line
if ! printf 'header = "Authorization: Bearer %s"\n' "$TOKEN" \
     | curl -fsS -K - https://api.cloudflare.com/client/v4/user/tokens/verify | grep -q '"status":"active"'; then
  echo "Cloudflare says this token is not valid/active. Nothing saved."; exit 1
fi
echo "   token is active"

mkdir -p "$DIR"
( umask 077; printf '%s' "$TOKEN" > "$FILE" )
echo ">> Saved for Terraform on this laptop: $FILE (600)"

printf '%s' "$TOKEN" | gh secret set CLOUDFLARE_API_TOKEN -R "$REPO"
echo ">> Saved as GitHub secret CLOUDFLARE_API_TOKEN for the PR plan gate"
unset TOKEN
