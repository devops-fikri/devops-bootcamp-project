#!/bin/bash
# First boot of the Ansible controller: install Ansible + git.
# Everything else (playbooks, inventory) is run from here, not from the laptop.
# apt steps retry because the regional Ubuntu mirror sometimes returns 503.
set -euxo pipefail
export DEBIAN_FRONTEND=noninteractive

retry() {
  for i in 1 2 3 4 5; do "$@" && return 0; echo "retry $i: $*"; sleep $((i * 15)); done
  return 1
}

retry apt-get update -y
retry apt-get install -y --no-install-recommends software-properties-common git
retry add-apt-repository --yes --update ppa:ansible/ansible
retry apt-get install -y --no-install-recommends ansible
ansible --version > /var/log/ansible-installed.log
