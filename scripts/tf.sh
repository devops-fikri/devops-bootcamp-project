#!/usr/bin/env bash
# Run terraform in terraform/infra (or terraform/github with TF_DIR=github) with the
# provider tokens loaded from the laptop, never from code.
#   scripts/tf.sh plan
#   TF_DIR=github scripts/tf.sh apply
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIR="${TF_DIR:-infra}"

CF_FILE="$HOME/.config/devops-bootcamp/cloudflare_api_token"
if [ "$DIR" = infra ]; then
  [ -s "$CF_FILE" ] || { echo "Run scripts/set-cloudflare-token.sh first"; exit 1; }
  CLOUDFLARE_API_TOKEN="$(cat "$CF_FILE")"
  export CLOUDFLARE_API_TOKEN
fi
if [ "$DIR" = github ]; then
  # your own gh login (repo admin) -- needed to manage repo settings
  GITHUB_TOKEN="$(gh auth token)"
  export GITHUB_TOKEN
fi

exec terraform -chdir="$ROOT/terraform/$DIR" "$@"
