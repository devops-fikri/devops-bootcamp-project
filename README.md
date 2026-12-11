# DevOps Bootcamp — Final Project

> **Trust Me, I'm a DevOps Engineer** — one system built with Linux, Git, GitHub, AWS, Cloudflare,
> Docker, CI/CD, Terraform, Ansible, Prometheus and Grafana.

## URLs

| What | URL |
|---|---|
| **Application** | <https://web.boyot.my> |
| **Monitoring (Grafana)** | <https://monitoring.boyot.my> |
| **Repository** | <https://github.com/devops-fikri/devops-bootcamp-project> |
| Documentation (this page) | <https://docs.boyot.my> |

![The app at web.boyot.my](docs/images/01-app-web-boyot-my.jpg)

---

## Architecture

```
                         Internet
                 ┌───────────┴────────────┐
        web.boyot.my                monitoring.boyot.my
     (DNS A, proxied)              (Cloudflare Tunnel)
                 │                          ▲  outbound only
┌─ AWS ap-southeast-1 ──────────────────────┼───────────────────────────────┐
│ devops-vpc 10.0.0.0/24                    │                               │
│                                           │                               │
│  public 10.0.0.0/25                       │  private 10.0.0.128/25        │
│  ┌──────────────────────────┐             │  ┌──────────────────────────┐ │
│  │ web server  10.0.0.5     │  :9100      │  │ monitoring  10.0.0.136   │ │
│  │ Elastic IP               │◀────────────┼──│ Prometheus  (127.0.0.1)  │ │
│  │ app container :80        │   scrape    └──│ Grafana     (127.0.0.1)  │ │
│  │ node_exporter :9100      │                │ cloudflared              │ │
│  └────────────▲─────────────┘                └────────────▲─────────────┘ │
│               │ AWS SSM (no port 22)                      │ AWS SSM       │
│               │          ┌──────────────────────────┐     │               │
│               └──────────│ Ansible controller       │─────┘               │
│                          │ 10.0.0.135               │                     │
│                          └──────────────────────────┘                     │
│  devops-igw (public route)          devops-ngw (private route → internet) │
│                                                                           │
│  S3: devops-bootcamp-terraform-fikri (state)   ECR: final-project-fikri   │
└───────────────────────────────────────────────────────────────────────────┘
   All three servers: SSM instance profile — the only way into the private subnet.
```

| Component | Value |
|---|---|
| Region | `ap-southeast-1` |
| VPC | `devops-vpc` `10.0.0.0/24` |
| Subnets | `devops-public-subnet` `10.0.0.0/25`, `devops-private-subnet` `10.0.0.128/25` |
| Route tables | `devops-public-route` (→ `devops-igw`), `devops-private-route` (→ `devops-ngw`) |
| `devops-public-sg` | 80 from anywhere · 9100 from `10.0.0.136/32` only · ~~22 from the VPC~~ removed (bonus: Ansible via SSM) |
| `devops-private-sg` | ~~22 from the VPC~~ removed — **no inbound rules at all** |
| Servers | web `10.0.0.5` + Elastic IP · controller `10.0.0.135` · monitoring `10.0.0.136` |
| State bucket | `devops-bootcamp-terraform-fikri` (versioned, encrypted, public access blocked) |
| ECR | `devops-bootcamp/final-project-fikri` |

## Repository layout

```
app/                  Infratify/ship app + multi-stage Dockerfile + nginx.conf
terraform/
  bootstrap/          S3 bucket for remote state (local state, run once)
  infra/              VPC, subnets, gateways, route tables, SGs, EC2, IAM, ECR, CI OIDC roles, Ansible-SSM bucket,
                      Cloudflare DNS + SSL + tunnel
  github/             repo, Pages custom domain, branch protection, Actions variables
ansible/
  inventory.aws_ec2.yml  dynamic inventory (finds servers by Name tag, connects through SSM)
  site.yml            entry point (docker → web → monitoring)
  playbooks/          controller.yml (prepares controller), docker.yml, web.yml, monitoring.yml
  files/ templates/   compose.yaml, Grafana provisioning + dashboard, prometheus.yaml
scripts/              ssh_config (SSH over SSM), run-ansible.sh, set-tunnel-token.sh,
                      set-cloudflare-token.sh, tf.sh (terraform with tokens loaded)
docs/images/          screenshots used on this page
.github/workflows/    pages.yml (docs), lint.yml (format checks), terraform-plan.yml (PR plan gate), app.yml (build → ECR → deploy)
```

---

## How it was built — step by step

Everything is run from Ubuntu (WSL) on the laptop. Tools: Terraform 1.17, AWS CLI v2 + Session
Manager plugin, Docker, git, gh.

### 1. Terraform backend (S3 state bucket)

The bucket cannot hold its own state, so it is created once from `terraform/bootstrap` with local state.

```bash
cd terraform/bootstrap
terraform init && terraform apply
```

`terraform/infra/providers.tf` then stores all other state in it:

```hcl
backend "s3" {
  bucket       = "devops-bootcamp-terraform-fikri"
  key          = "final-project/terraform.tfstate"
  region       = "ap-southeast-1"
  encrypt      = true
  use_lockfile = true
}
```

### 2. Network, security groups and servers

```bash
cd terraform/infra
terraform init
terraform plan -out=infra.tfplan
terraform apply infra.tfplan     # 35 resources
terraform output                 # Elastic IP, instance ids, SSM commands, ECR URL
```

- **Network** — `network.tf`: one VPC, public + private subnet, internet gateway, NAT gateway, two route tables.
- **Security groups** — `security.tf`: rules exactly as in the table above.
- **EC2** — `ec2.tf`: Ubuntu 24.04, fixed private IPs, IMDSv2 required. The controller installs Ansible on first boot (`userdata-controller.sh`, with retries).
- **IAM** — `iam.tf`: one role per server. All get `AmazonSSMManagedInstanceCore`; only the web server also gets `AmazonEC2ContainerRegistryReadOnly`.

Check all three are reachable through SSM:

```bash
aws ssm describe-instance-information --query 'InstanceInformationList[].[InstanceId,PingStatus,IPAddress]' --output text
```

### 3. Docker image → private ECR

`app/Dockerfile` is multi-stage: Node builds the static site and runs the pre-flight test,
then only the built files are copied into a small nginx image (~75 MB).

```dockerfile
FROM node:22-alpine AS build
...
RUN npm test && npm run build

FROM nginx:1.27-alpine AS runtime
COPY --from=build /app/dist /usr/share/nginx/html
```

```bash
cd app
REPO=$(terraform -chdir=../terraform/infra output -raw ecr_repository_url)
docker build -t final-project:local .
aws ecr get-login-password | docker login --username AWS --password-stdin ${REPO%%/*}
docker tag final-project:local $REPO:latest && docker push $REPO:latest
```

The web server pulls this image with its **instance IAM role** (Amazon ECR credential helper),
so no password is stored on the server.

### 4. Configuration with Ansible — run from the controller

The controller is in the private subnet, so the laptop reaches it through an **SSM session**
(`scripts/ssh_config` — no inbound port needed). `scripts/run-ansible.sh` copies `ansible/` to the
controller and runs the playbooks **on the controller**:

```bash
scripts/run-ansible.sh
```

**Ansible without port 22 (bonus).** The controller does not SSH into the servers. It uses the
**`community.aws.aws_ssm`** connection plugin: every task goes controller → AWS SSM API → SSM agent on
the server, which only makes outbound HTTPS connections. So the security groups have **no port 22**
at all, and no SSH private key exists on the controller.

- `ansible/inventory.aws_ec2.yml` — **dynamic inventory** (`amazon.aws.aws_ec2`): finds the servers by
  their `Name` tag and connects by instance ID, so a rebuilt server is picked up automatically.
- `ansible/group_vars/docker_hosts.yml` — `ansible_connection: community.aws.aws_ssm` and the S3 bucket
  the plugin uses to move module files (presigned URLs, objects expire after 1 day).
- `terraform/infra/ansible-ssm.tf` — that bucket, plus extra rights for the **controller role only**:
  `ssm:StartSession` on the web and monitoring servers, `ec2:DescribeInstances`, and the bucket.
- `ansible/playbooks/controller.yml` — installs boto3 and AWS's `session-manager-plugin` on the controller.

```bash
$ ansible-inventory --host devops-web-server | grep -E 'ansible_(connection|host)'
    "ansible_connection": "community.aws.aws_ssm",
    "ansible_host": "i-015ac6f69a7603c0c",
$ bash -c 'echo > /dev/tcp/10.0.0.5/22'      # from the controller
10.0.0.5:22 blocked
```

| Playbook | What it does |
|---|---|
| `playbooks/controller.yml` | Runs on the controller itself: boto3 + Session Manager plugin for the SSM connection |
| `playbooks/docker.yml` | Installs Docker on both servers with the Galaxy role **`geerlingguy.docker`** |
| `playbooks/web.yml` | ECR credential helper → pulls the image → runs container `app` on port **80** → installs **node_exporter** (`prometheus.prometheus.node_exporter`) |
| `playbooks/monitoring.yml` | Sends `compose.yaml`, `prometheus.yaml`, Grafana provisioning → `docker compose up` (Prometheus, Grafana, cloudflared) |

**Idempotent** — running it again changes nothing:

```
PLAY RECAP *********************************************************************
devops-monitoring-server   : ok=27   changed=0    unreachable=0    failed=0    skipped=12
devops-web-server          : ok=53   changed=0    unreachable=0    failed=0    skipped=23
```

### 5. Monitoring stack (containers)

`ansible/files/compose.yaml` on the monitoring server:

- **Prometheus** — config is a **bind mount** (`./prometheus:/etc/prometheus`), data in named volume `prometheus-data`. Scrapes `10.0.0.5:9100`.
- **Grafana** — data in **named volume `grafana-data`** (survives the container being removed). Data source and the
  dashboard are provisioned from files, so they exist on first start.
- **Dashboard (Grafana 1: import → adjust → export)** — imported *Node Exporter Full* (grafana.com ID 1860),
  adjusted it (data source fixed to our Prometheus, title *Web Server - Node Exporter Full*, fixed uid), then
  **exported the JSON** to `ansible/files/grafana/node-exporter-full.json`. Ansible copies that export to the
  server and Grafana loads it from `ansible/files/grafana/dashboards.yaml`.
- Both listen on `127.0.0.1` only; nothing on this server is reachable from outside.

`ansible/templates/prometheus.yaml.j2`:

```yaml
scrape_configs:
  - job_name: node_exporter
    static_configs:
      - targets: ['10.0.0.5:9100']
```

Grafana at `monitoring.boyot.my` — **Web Server - Node Exporter Full** dashboard with live CPU, memory and
disk metrics from the web server (`10.0.0.5:9100`):

![Grafana dashboard with web server metrics](docs/images/04-grafana-dashboard.jpg)

### 6. Domain and secure access (Cloudflare)

| Hostname | How |
|---|---|
| `web.boyot.my` | DNS **A** record → web server Elastic IP, proxied. SSL/TLS mode **Flexible** (browser ⇄ Cloudflare HTTPS, Cloudflare ⇄ server HTTP :80) |
| `monitoring.boyot.my` | **Cloudflare Tunnel** `devops-final-monitoring` → `http://grafana:3000`. `cloudflared` runs as a container next to Grafana and only makes **outbound** connections |

The tunnel token is never committed: `scripts/set-tunnel-token.sh` reads it hidden and stores it only
on the controller, and Ansible writes it into a `0600` env file on the monitoring server.

The monitoring server has **no public IP and no inbound rule at all** — not even SSH (Ansible reaches it through SSM).

All of this is **Terraform** (`terraform/infra/cloudflare.tf`, Cloudflare provider v5): the SSL mode, the
`web` / `docs` / `monitoring` DNS records, the tunnel and its route. The `web` record points at
`aws_eip.web.public_ip`, so a rebuilt server updates DNS by itself.

![Cloudflare tunnel healthy](docs/images/03-cloudflare-tunnel-healthy.jpg)

![Grafana login at monitoring.boyot.my](docs/images/02-grafana-login.jpg)

### 7. Documentation

This README is published with **GitHub Pages** by the workflow `.github/workflows/pages.yml`
on every push to `main`, on the custom domain **<https://docs.boyot.my>**:

1. Cloudflare DNS: `docs` **CNAME** → `devops-fikri.github.io`, **DNS only** (grey cloud), so GitHub can
   issue its own HTTPS certificate (`cloudflare_dns_record.docs` in `terraform/infra/cloudflare.tf`).
2. GitHub Pages: custom domain `docs.boyot.my`, **Enforce HTTPS** on (`github_repository_pages.docs` in
   `terraform/github/main.tf`).
3. The old `devops-fikri.github.io/devops-bootcamp-project/` address now redirects (301) to `docs.boyot.my`.

### 9. Infrastructure as code — full coverage (bonus)

Everything this project uses is described in Terraform, in three state files in the same S3 bucket:

| Folder | Provider | What it owns |
|---|---|---|
| `terraform/bootstrap` | AWS | the state bucket itself (local state, run once) |
| `terraform/infra` | AWS + **Cloudflare** | VPC, subnets, gateways, routes, SGs, EC2 + EIP, IAM roles, ECR, OIDC/CI roles, Ansible-SSM bucket, **DNS records, SSL mode, tunnel + route** |
| `terraform/github` | **GitHub** | the repo, **Pages** (custom domain + HTTPS), **branch protection** (plan gate), Actions variables (role ARNs read from the infra state) |

Things first made by hand (dashboard / `gh`) were adopted with **`import` blocks**
(`cloudflare-imports.tf`, `github/imports.tf`), so nothing was recreated. Afterwards both
`scripts/tf.sh plan` and `TF_DIR=github scripts/tf.sh plan` report **No changes**.

**Tokens never touch the code.** `scripts/set-cloudflare-token.sh` reads the Cloudflare API token at a
hidden prompt, checks it, and stores it in `~/.config/devops-bootcamp/` (mode 600) and as the GitHub
secret `CLOUDFLARE_API_TOKEN` (so the PR plan can read Cloudflare too). `scripts/tf.sh` loads it into the
environment; the GitHub root uses your own `gh auth token`. The token only has DNS + Zone Settings edit on
`boyot.my` and Tunnel edit on the account.

The servers ignore newer Ubuntu images (`lifecycle { ignore_changes = [ami] }`), so a new AMI release can
never make a plan rebuild a running server.

The only secrets not in Terraform are on purpose: the tunnel token (kept on the controller, see step 6)
and the Grafana admin password (generated by Ansible on the controller), so they never land in state.

### 8. CI/CD (bonus)

| Workflow | Trigger | What it does |
|---|---|---|
| `pages.yml` | push to `main` (README/docs) | Builds this README with Jekyll and deploys it to GitHub Pages |
| `lint.yml` | every push / PR | `terraform fmt -check` + `terraform validate` (all three folders), `yamllint` (Ansible, workflows), `shellcheck` (scripts), app pre-flight `npm test` |
| `terraform-plan.yml` | every PR to `main` | `terraform plan` of `terraform/infra` against the real state with a **read-only** role, result posted as a PR comment. **Required check** — `main` is protected, a PR cannot merge until the plan passes |
| `app.yml` | push to `main` under `app/` | **Build** the multi-stage image → **push** `:<sha>` and `:latest` to private ECR → **deploy**: asks the Ansible controller (via SSM) to run `playbooks/web.yml`, which pulls the new image and recreates the container → smoke test `https://web.boyot.my` |

**No AWS keys in GitHub.** The workflows log in to AWS with **OIDC**. `terraform/infra/cicd.tf` creates
the GitHub OIDC provider and the role `devops-github-actions-role`, which:

- can only be assumed from **this repo's `main` branch** (and its `production` environment),
- can only push to **this ECR repository**,
- can only run `AWS-RunShellScript` on the **Ansible controller**.

Its ARN is stored as the repository variable `AWS_ROLE_ARN` (not a secret).

**Plan gate.** A second role, `devops-github-plan-role`, can only be assumed by **pull_request** jobs of
this repo and only has AWS `ReadOnlyAccess`, so a PR can *show* what would change but never change it
(PRs from forks get no OIDC token at all). The plan runs with `-lock=false` because it never writes state.
Branch protection on `main` requires the **Terraform plan** check (plus lint) to pass before a PR can merge:

```
PR opened ──► terraform-plan.yml ──► OIDC (read-only) ──► terraform plan ──► comment on PR
                                                                  │
                         fails? ──► merge button blocked ◄────────┘
```

Deploying through the controller keeps one source of truth: CI runs the same Ansible play as a
manual run, so a manual `ansible-playbook` right after a CI deploy still reports `changed=0`.

```
build-push  ──►  docker build app/  ──►  ECR :<sha> + :latest
deploy      ──►  SSM → controller → ansible-playbook playbooks/web.yml → web server pulls + restarts
            ──►  curl https://web.boyot.my  → 200
```

## Bonus summary

| Bonus | Done by |
|---|---|
| IaC — full coverage (+3%) | AWS **and** Cloudflare (`terraform/infra`) **and** GitHub settings (`terraform/github`); dashboard-made items imported, plans show no changes |
| CI/CD — push image to ECR (+3%) | `app.yml` job *Build and push to ECR* |
| CI/CD — deploy image to web server (+4%) | `app.yml` job *Deploy via Ansible controller (SSM)* |
| CI/CD — code format checked (+2%) | `lint.yml` (terraform fmt, yamllint, shellcheck) |
| GitHub — plan gate on PR (+3%) | `terraform-plan.yml` + branch protection on `main` (required check *Terraform plan*) |
| GitHub — Pages on own domain (+2%) | <https://docs.boyot.my> (Cloudflare CNAME + Pages custom domain, HTTPS enforced) |
| AWS — Ansible without port 22 (+3%) | `community.aws.aws_ssm` connection + dynamic inventory; port 22 removed from both SGs (`ansible-ssm.tf`, `security.tf`) |
| AWS — IAM least privilege per server (+2%) | `iam.tf`: separate role per server; only the web server can read ECR. CI role scoped in `cicd.tf` |

---

## Verify

```bash
curl -I https://web.boyot.my                         # 200
curl -s https://monitoring.boyot.my/api/health       # {"database":"ok",...}
curl -m 5 http://<web-elastic-ip>:9100/metrics       # times out — 9100 is only open to 10.0.0.136
```

## Tear down

```bash
scripts/tf.sh destroy        # AWS + the Cloudflare records and tunnel (GitHub settings are left alone)
```

Rebuild: `scripts/tf.sh apply` (the `web` record follows the new Elastic IP and a new tunnel is created),
copy the new tunnel token from the Cloudflare dashboard into `scripts/set-tunnel-token.sh`, then
`scripts/run-ansible.sh`. Delete `cloudflare-imports.tf` first — its IDs only match the original items.
