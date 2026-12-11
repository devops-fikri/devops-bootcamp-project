#!/usr/bin/env bash
# Copy ansible/ to the Ansible controller and run the playbooks THERE.
# The laptop only ships files (over an SSM session -- no open port 22 anywhere);
# the controller then configures the servers through AWS SSM, not SSH.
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

echo ">> Run playbooks on the controller"
$SSH "$HOST" "cd ~/ansible \
  && ansible-galaxy install -r requirements.yml -p roles >/dev/null \
  && ansible-galaxy collection install -r requirements.yml -p collections >/dev/null \
  && ANSIBLE_FORCE_COLOR=1 ansible-playbook -i localhost, -c local playbooks/controller.yml \
  && ANSIBLE_FORCE_COLOR=1 ansible-playbook site.yml $*"
