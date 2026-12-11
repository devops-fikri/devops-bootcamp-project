#!/usr/bin/env bash
# Copy ansible/ to the Ansible controller over SSH-over-SSM and run the playbook THERE.
# The laptop only ships files; all configuration runs from the controller (10.0.0.135).
#
# Usage:  scripts/run-ansible.sh [extra ansible-playbook args]   e.g.  --check --diff
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SSH="ssh -F $ROOT/scripts/ssh_config"
HOST=devops-ansible-controller

echo ">> Sync ansible/ to $HOST:~/ansible"
rsync -az --delete -e "$SSH" \
  --exclude roles/ --exclude collections/ --exclude .secrets/ \
  "$ROOT/ansible/" "$HOST:ansible/"

echo ">> Copy SSH key the controller uses to reach the targets"
rsync -a --chmod=F600 -e "$SSH" ~/.ssh/devops-final "$HOST:.ssh/devops-final"

echo ">> Run playbook on the controller"
$SSH "$HOST" "cd ~/ansible \
  && ansible-galaxy install -r requirements.yml -p roles >/dev/null \
  && ansible-galaxy collection install -r requirements.yml -p collections >/dev/null \
  && ANSIBLE_FORCE_COLOR=1 ansible-playbook site.yml $*"
