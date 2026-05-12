# Technical Documentation — GoCyc DevSecOps Infrastructure

## Table of Contents
1. [Project Overview](#project-overview)
2. [Architecture](#architecture)
3. [Infrastructure Components](#infrastructure-components)
4. [Directory Structure](#directory-structure)
5. [Modules](#modules)
6. [Deployment Process](#deployment-process)
7. [Environment Configuration](#environment-configuration)
8. [Security Considerations](#security-considerations)
9. [Networking](#networking)
10. [Monitoring & Logging](#monitoring--logging)
11. [Prerequisites](#prerequisites)
12. [Deployment Guide](#deployment-guide)
13. [Troubleshooting](#troubleshooting)

---

## Project Overview

**GoCyc DevSecOps** is an Infrastructure-as-Code project using Terraform to deploy and manage a containerized Laravel application (api + admin) on AWS. The project follows a DevSecOps approach with emphasis on security-by-default, observability, and CI-driven deployment.

### Key Features
- **Dual-phase deployment:** bootstrap (state backend + ECR) and main infrastructure
- **Multi-environment ready:** dev and prd tfvars; currently only dev is provisioned
- **Container orchestration:** Amazon ECS with EC2 launch type (bridge network mode)
- **Database:** MariaDB 11.4 on RDS, isolated from the internet, encrypted at rest
- **Monitoring:** Prometheus + Grafana + Loki stack on a dedicated EC2, fed by cAdvisor + Promtail on each ECS host
- **Secrets:** SSM Parameter Store SecureStrings for DB password and Laravel APP_KEYs
- **Edge TLS:** Cloudflare in front of admin / api / monitoring (Flexible SSL, origin serves HTTP)
- **CI-driven deploy:** GitHub Actions workflows in the HQ app repo build images and run `terraform apply` against this repo via a PAT-authenticated checkout

---

## Architecture

### High-level

```
                 ┌─────────────────────────────────────────┐
                 │           Cloudflare (DNS + Proxy)      │
                 │  admin.exegide.com / api.exegide.com    │
                 │       monitoring.exegide.com            │
                 │     (Flexible SSL: edge HTTPS,          │
                 │      origin HTTP on :80)                │
                 └────────────────────┬────────────────────┘
                                      │ HTTP/80
                                      ▼
┌─────────────────────────────────────────────────────────────────┐
│                         AWS Cloud (eu-west-3)                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │                     VPC (10.0.0.0/16)                     │  │
│  │                                                            │  │
│  │  Public subnets — 10.0.5.0/24, 10.0.6.0/24                │  │
│  │    ECS hosts: api EC2 (port 80) + admin EC2 (port 80)     │  │
│  │    Monitoring EC2 (private IP pinned to 10.0.5.250)       │  │
│  │    Plus cadvisor :8083 + promtail on each ECS host        │  │
│  │                                                            │  │
│  │  Public subnets — 10.0.3.0/24, 10.0.4.0/24 (reserved/EC2  │  │
│  │    module commented out)                                  │  │
│  │                                                            │  │
│  │  Isolated subnets — 10.0.1.0/24, 10.0.2.0/24              │  │
│  │    RDS MariaDB (no internet route)                        │  │
│  │                                                            │  │
│  │  IGW for public egress; no NAT (cost-free path)           │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                  │
│  ECS Cluster: gocyc-dev-ecs-cluster                              │
│    • dev-service-api: container 8080 → host 80                   │
│    • dev-service-admin: container 8080 → host 80                 │
│      (admin owns the schema: migrations + seeders on boot)       │
│                                                                  │
│  ECR: gocyc-ecr-dev-api, gocyc-ecr-dev-admin                     │
│  SSM: /dev/rds/db_password, /dev/app/{api,admin}/app_key         │
│  S3: gocyc-dev-automate (terraform state + monitoring assets)    │
└─────────────────────────────────────────────────────────────────┘
```

### Deployment flow

```
Phase 1 — Bootstrap (one-time, local)
  └─ S3 state bucket
  └─ ECR repos (api + admin)

Phase 2 — Main infrastructure (CI-driven, see §Deployment Process)
  └─ Network (VPC, subnets, SGs, IGW)
  └─ IAM (ECS instance role, ECS task execution role, monitoring instance role)
  └─ Random passwords → SSM SecureStrings
  └─ RDS (MariaDB 11.4, isolated subnets, SG-restricted to ECS SG)
  └─ ECS (cluster, task defs with env + secrets, ASGs, services)
  └─ Monitoring (provisioning assets to S3 → EC2 user_data syncs + runs compose)
```

---

## Infrastructure Components

### 1. AWS ECR (Elastic Container Registry)
- Private registry for the two custom images.
- Repos: `gocyc-ecr-dev-api`, `gocyc-ecr-dev-admin`.
- Image scanning on push enabled, mutable tags (both `:latest` and `:<git-sha>` pushed by CI).

### 2. AWS ECS (Elastic Container Service)
- **Cluster:** `gocyc-dev-ecs-cluster`.
- **Launch type:** EC2 (one ASG per service, `desired/min/max = 1`, t3.small).
- **Network mode:** bridge.
- **Task definitions:**

  | Service | Memory | CPU | Container Port | Host Port | DB_OWNER | RUN_SEEDERS |
  |---|---|---|---|---|---|---|
  | api   | 1024 MB | 128 units | 8080 | 80 | false | (unset) |
  | admin | 256 MB  | 128 units | 8080 | 80 | true  | true |

- **Deployment config:** `deployment_minimum_healthy_percent = 0`, `deployment_maximum_percent = 100`, `availability_zone_rebalancing = "DISABLED"`. Stops old task before starting new — required because static `hostPort: 80` prevents two revisions co-existing on the same host.
- **Placement:** `attribute:ecs.availability-zone in [eu-west-3a, eu-west-3b]`.
- **Logs:** container `stdout`/`stderr` via Docker `json-file` driver on the EC2 host, picked up by Promtail and shipped to Loki. **CloudWatch is intentionally not used** (cost trade-off).

### 3. AWS RDS (Relational Database Service)
- Engine: MariaDB **11.4** (pinned; AWS rejects unpinned major versions).
- Instance class: `db.t3.micro`, allocated storage 10 GB.
- `publicly_accessible = false`, `storage_encrypted = true`.
- Subnet group: the isolated RDS subnets (no route to IGW).
- Credentials: username from tfvar `db_username` (default `hq`); password generated by `random_password` at apply time and stored as SSM SecureString.

### 4. VPC & Networking
- VPC CIDR: 10.0.0.0/16, single VPC, two AZs.
- Subnet plan (per `terraform/modules/network/variables.tf`):

  | Tier | Purpose | CIDR | Public IP on launch | Route to IGW |
  |---|---|---|---|---|
  | RDS isolated | RDS only | 10.0.1.0/24, 10.0.2.0/24 | no | no |
  | EC2 public (reserved) | unused — EC2 module is commented out | 10.0.3.0/24, 10.0.4.0/24 | yes | yes |
  | ECS public | ECS hosts + monitoring EC2 | 10.0.5.0/24, 10.0.6.0/24 | yes | yes |

- Internet Gateway only. **No NAT Gateway** (cost-free; ECS hosts have public IPs and reach the internet directly).

### 5. Security Groups
- **ECS SG (`dev-ecs-sg`)**
  - Ingress: `:80` from `0.0.0.0/0` (Cloudflare-proxied app traffic).
  - Ingress: `:8083` from monitoring SG (cAdvisor scrape).
  - Egress: all.
- **RDS SG (`dev-rds-sg`)**
  - Ingress: `:3306` from ECS SG only (no `0.0.0.0/0`).
  - Egress: all.
- **Monitoring SG (`dev-monitoring-sg`)**
  - Ingress: `:80` from `0.0.0.0/0` (Grafana, Cloudflare-proxied).
  - Ingress: `:9090` from `0.0.0.0/0` (Prometheus UI; future hardening: restrict).
  - Ingress: `:3100` from ECS SG only (Loki ingest from Promtail).
  - Egress: all.

### 6. Monitoring Stack
- **Monitoring EC2** (t3.small, ECS-optimized AL2 AMI, pinned private IP `10.0.5.250`, 30 GB encrypted gp3).
  - Provisioning: at boot the EC2 IAM role lets it `aws s3 sync` `s3://gocyc-dev-automate/monitoring/` to `/opt/monitoring/`, then `docker compose up -d`.
  - Compose services on the monitoring host:
    - **Prometheus** (`prom/prometheus:v3.11.3`) — scrapes cAdvisor on each ECS host every 15s. Targets baked into `prometheus.yml` from `data.aws_instances` at apply time.
    - **Grafana** (`grafana/grafana:13.0.1`) — port 80 on the host. Datasources auto-provisioned: Prometheus + Loki. Iban's `cadvisor.json` dashboard provisioned automatically.
    - **Loki** (`grafana/loki:3.2.0`) — port 3100 (only reachable from ECS SG). Local filesystem storage, 7-day retention.
- **cAdvisor + Promtail on each ECS host** (started via the ASG launch template's `user_data`, not as ECS tasks):
  - cAdvisor on `:8083` (scraped by Prometheus).
  - Promtail tails `/var/lib/docker/containers/*/*-json.log` and pushes to `http://10.0.5.250:3100`.

### 7. IAM
- **`terraform-execution-role`** — has `s3:GetObject/PutObject/DeleteObject` on the tf state bucket and DynamoDB locking actions. Note: the role's trust policy currently uses `ecs-tasks.amazonaws.com` as principal (legacy misnomer; cleanup pending).
- **ECS instance role + profile** (`dev-ecs-instance-role`) — attached to each ECS host's launch template. Managed policies: `AmazonEC2ContainerServiceforEC2Role`, `AmazonEC2ContainerRegistryReadOnly`, `CloudWatchAgentServerPolicy` (legacy attachment), `AmazonSSMManagedInstanceCore` (for SSM Session Manager).
- **ECS task execution role** (`dev-ecs-task-execution-role`) — attached to both task definitions. Managed `AmazonECSTaskExecutionRolePolicy` + a tight inline policy granting `ssm:GetParameters` on just the DB password and APP_KEY parameter ARNs, plus `kms:Decrypt`.
- **Monitoring instance role** (`dev-monitoring-role`) — `s3:GetObject` + `s3:ListBucket` scoped to the `monitoring/` prefix of the state bucket, plus `AmazonSSMManagedInstanceCore`.

(No separate "ECS task role" — application code doesn't call AWS APIs directly.)

### 8. Secrets (SSM Parameter Store SecureString)
- `/dev/rds/db_password` — 32-char random password, injected into RDS at create time and into ECS containers via the task def `secrets` block.
- `/dev/app/api/app_key` — `base64:<32 random bytes>`, Laravel APP_KEY for the api service.
- `/dev/app/admin/app_key` — same for admin.

### 9. S3 Backend & Monitoring Assets
- Bucket: `gocyc-dev-automate` (created in the bootstrap phase).
- Holds:
  - `terraform.tfstate` (with versioning enabled).
  - `monitoring/grafana/datasources.yml`, `monitoring/grafana/dashboards.yml`, `monitoring/grafana/dashboards/cadvisor.json`.
  - `monitoring/prometheus/prometheus.yml` (templated each apply with current api/admin private IPs).
  - `monitoring/loki/loki-config.yml`.
  - `monitoring/docker-compose.yml` (templated with the Grafana admin password).

---

## Directory Structure

```
projet_final-devsecops/
├── README.md
├── TECHNICAL.md                         # This file
├── deploy_bootstrap.sh                  # Local one-shot bootstrap script
├── deploy_infra.sh                      # Local apply script (alternative to CI)
│
├── bootstrap/                           # Phase 1: state backend + ECR
│   ├── main.tf
│   ├── variables.tf
│   ├── outputs.tf
│   ├── env/{dev,prd}/terraform.tfvars
│   └── modules/{S3,ECR}/
│
├── terraform/                           # Phase 2: main infrastructure
│   ├── main.tf
│   ├── variables.tf
│   ├── outputs.tf
│   ├── env/{dev,prd}/{backend.tfbackend,terraform.tfvars}
│   └── modules/
│       ├── network/
│       ├── IAM/
│       ├── EC2/                         # Unused — kept for reference, commented out in main.tf
│       ├── ECS/
│       ├── RDS/
│       └── monitoring/
│           └── files/
│               ├── docker-compose.yml.tftpl
│               ├── grafana/
│               │   ├── datasources.yml
│               │   ├── dashboards.yml
│               │   └── dashboards/cadvisor.json
│               ├── prometheus/prometheus.yml.tftpl
│               └── loki/loki-config.yml
│
└── .github/workflows/
    ├── infra-deploy.yaml                # Currently a stub
    └── infra-drift-detection.yml        # Drift detection (planned, on a feature branch)
```

---

## Modules

### Bootstrap modules

**S3** (`bootstrap/modules/S3/`)
Creates the state bucket with versioning, private ACL, and public access blocks.

**ECR** (`bootstrap/modules/ECR/`)
Creates one ECR repo per call (`api`, `admin`) with image-scan-on-push.

### Main infrastructure modules

**Network** (`terraform/modules/network/`)
VPC, three subnet tiers (isolated for RDS, public for ECS+monitoring), IGW, public route table, isolated route table (no IGW route), security groups for ECS / RDS / EC2 (EC2 SG kept for the reserved subnets, unused today).

**IAM** (`terraform/modules/IAM/`)
- `terraform-execution-role` (state bucket + DynamoDB locking).
- `ecs-instance-role` + `instance-profile` (used by ECS hosts).
- `ecs-task-execution-role` (used by ECS to pull images and fetch SSM secrets).

**EC2** (`terraform/modules/EC2/`)
**Not used by the current stack** — the module call is commented out in `terraform/main.tf`. The actual EC2 instance for monitoring lives in the `monitoring` module.

**ECS** (`terraform/modules/ECS/`)
ECS cluster, task definitions (api + admin) with environment + secrets, launch templates with cAdvisor + Promtail `docker run` baked into user_data, ASGs (one per service, fixed size 1), capacity providers, ECS services (one per service, with the strict `deployment_minimum_healthy_percent = 0 / maximum_percent = 100` config).

**RDS** (`terraform/modules/RDS/`)
MariaDB 11.4, db.t3.micro, encrypted, isolated subnets, SG accepts only ECS SG on 3306.

**Monitoring** (`terraform/modules/monitoring/`)
Security group, monitoring EC2 with pinned private IP and IAM instance profile, S3 uploads for all provisioning assets, IAM policy granting the EC2 read on those S3 keys, cross-SG ingress rule on monitoring SG for `:3100` from ECS SG. `user_data_replace_on_change = true` so any change to the boot script forces a fresh instance (cloud-init only runs user_data on first boot).

---

## Deployment Process

There are two ways to apply changes:

### A) From the HQ app repo via GitHub Actions (production path)

This is the actual deploy chain used day-to-day. The HQ repo (`SquidRings1/HQ`) has two workflows:

- **`deploy.yml`** — builds + pushes the api and admin images to ECR (both `:latest` and `:<git-sha>` tags), then forces an ECS rollout via `aws ecs update-service --force-new-deployment`. Triggered by a `v*.*.*` git tag or manual dispatch.
- **`apply.yml`** — `workflow_dispatch` only. Checks out **this** infra repo using a fine-grained PAT (`INFRA_REPO_TOKEN`), runs `terraform init` + `terraform apply -auto-approve` for the chosen environment. Acts as the manual approval gate for infra changes.

Required HQ secrets/variables:
- Secret `AWS_SECRET_KEY` — IAM user secret access key.
- Secret `INFRA_REPO_TOKEN` — PAT with `Contents: read` on this repo.
- Variables `AWS_ACCESS_KEY`, `AWS_REGION`, `ECR_REPO_API`, `ECR_REPO_ADMIN`.

### B) Local one-shot scripts (debug / fallback)

```bash
# Phase 1 (run once per environment, locally)
./deploy_bootstrap.sh

# Phase 2 (anytime — same effect as Apply infra workflow)
./deploy_infra.sh
```

These scripts assume your local AWS CLI is configured with credentials that have the required permissions.

---

## Environment Configuration

### `bootstrap/env/dev/terraform.tfvars`
```hcl
environment    = "dev"
s3_bucket_name = "gocyc-dev-automate"
```

### `terraform/env/dev/terraform.tfvars`
```hcl
s3_aws_region          = "eu-west-3"
s3_bucket_name         = "gocyc-dev-automate"
environment            = "dev"
db_identifier          = "gocyc-dev-postgres"
db_name                = "gocycdevpostgresrds"
ecr_registry_url_api   = "873325492354.dkr.ecr.eu-west-3.amazonaws.com/gocyc-ecr-dev-api"
ecr_registry_url_admin = "873325492354.dkr.ecr.eu-west-3.amazonaws.com/gocyc-ecr-dev-admin"
```

(`db_username` defaults to `hq` in `terraform/variables.tf`; not set in tfvars. VPC and subnet CIDRs are defaults in the network module's `variables.tf`.)

### `terraform/env/dev/backend.tfbackend`
```hcl
bucket  = "gocyc-dev-automate"
key     = "terraform.tfstate"
region  = "eu-west-3"
encrypt = true
```

(DynamoDB locking is not currently configured — would be a future hardening.)

---

## Security Considerations

### Network
- ✓ RDS in isolated subnets, no route to IGW, SG restricted to ECS SG on port 3306.
- ✓ Origin EC2s never expose 3306, 8080, 9090, or 3100 to the public internet.
- ✗ ECS hosts have public IPs (acceptable here because Cloudflare is in front; future hardening: move to private subnets behind an ALB).
- ✗ Prometheus UI on `:9090` is reachable on the monitoring host's public IP from `0.0.0.0/0` (future hardening: restrict to Cloudflare IP ranges or behind an auth proxy).

### Secrets
- ✓ DB password and Laravel APP_KEYs generated at apply time, never in git.
- ✓ Stored as SSM SecureString, fetched by ECS at task start via the `secrets` block.
- ✓ Task execution role can read only the specific parameter ARNs needed.

### Data
- ✓ RDS storage encrypted (default AWS KMS key).
- ✓ EBS volumes encrypted (EC2 launch templates + monitoring instance).
- ✓ S3 state bucket has versioning enabled.

### Edge
- ✓ Cloudflare Flexible SSL — TLS terminated at the edge.
- ✗ CF-to-origin leg is plain HTTP (acceptable for a school project; future hardening: switch to Full (strict) with a Cloudflare Origin Certificate).

### Operational
- ✓ EC2 access via SSM Session Manager (no SSH keys, no port 22 opened).
- ✓ ECS task execution role uses least-privilege SSM access (specific ARNs, not `*`).
- ✗ MFA on the deployment IAM user — recommended but not enforced.
- ✗ CloudTrail / centralized audit logging — not configured.

---

## Networking

### VPC layout

| Tier | Purpose | CIDR | Public IP | Route table |
|---|---|---|---|---|
| Isolated | RDS only | 10.0.1.0/24, 10.0.2.0/24 | no | local only |
| Public (reserved) | EC2 module — unused | 10.0.3.0/24, 10.0.4.0/24 | yes | IGW |
| Public (ECS) | ECS hosts + monitoring EC2 | 10.0.5.0/24, 10.0.6.0/24 | yes | IGW |

### Security group rules

**ECS SG** (`dev-ecs-sg`)
```
Ingress:
  tcp 80    from 0.0.0.0/0          (Cloudflare-proxied app traffic)
  tcp 8083  from monitoring SG      (cAdvisor scrape from Prometheus)

Egress: all
```

**RDS SG** (`dev-rds-sg`)
```
Ingress:
  tcp 3306  from ECS SG             (MariaDB)

Egress: all
```

**Monitoring SG** (`dev-monitoring-sg`)
```
Ingress:
  tcp 80    from 0.0.0.0/0          (Grafana, Cloudflare-proxied)
  tcp 9090  from 0.0.0.0/0          (Prometheus UI — see hardening note)
  tcp 3100  from ECS SG             (Loki ingest from Promtail)

Egress: all
```

(The unused EC2 module's SG also exists with stale ingress on `:8080` / `:8081`. Safe because the EC2 module isn't instantiated, so nothing uses that SG.)

---

## Monitoring & Logging

### Metrics
- **cAdvisor** runs as a `docker run` on each ECS host (started by the ASG launch template's user_data), exposing `:8083` for Prometheus to scrape.
- **Prometheus** on the monitoring host scrapes both cadvisors every 15s. Static targets are baked into `prometheus.yml` from `data.aws_instances` at apply time, so a replacement ECS instance requires a re-apply to refresh the targets.

### Logs
- **Promtail** runs alongside cAdvisor on each ECS host. It tails `/var/lib/docker/containers/*/*-json.log` and pushes via private VPC to Loki at `http://10.0.5.250:3100/loki/api/v1/push` (monitoring host's pinned private IP).
- **Loki** stores logs locally on the monitoring host's EBS, 7-day retention.

### Visualization
- **Grafana** on the monitoring host, port 80 (so Cloudflare can proxy it on standard ports). Two datasources auto-provisioned: Prometheus + Loki. Iban's cAdvisor dashboard pre-loaded from `files/grafana/dashboards/cadvisor.json`.
- Access: `https://monitoring.exegide.com` (proxied) with username `admin` and the password from the `grafana_admin_password` module input (default `admin`, prompts to change on first login).

### Provisioning
All Grafana / Prometheus / Loki configs live under `terraform/modules/monitoring/files/`. Terraform uploads each file to `s3://<state-bucket>/monitoring/` (small ones via `aws_s3_object.content` + `templatefile()`, larger ones like `cadvisor.json` as raw `source` uploads). The monitoring EC2's user_data does `aws s3 sync` at boot to populate `/opt/monitoring/`. To change a dashboard or scrape config: edit the file in this repo → run Apply infra → next monitoring boot picks up the change.

---

## Prerequisites

### Local machine (only for the local-script path)
- Terraform 1.5+
- AWS CLI v2
- `gh` CLI (optional, for opening PRs)

### AWS account
- IAM user / role with the permissions listed below.
- Credentials configured via `aws configure` or env vars.

### Permissions required
EC2, VPC, RDS, ECS, IAM (roles + policies + instance profiles), S3, ECR, KMS, SSM Parameter Store.

---

## Deployment Guide

### One-time (per environment)

1. Edit `bootstrap/env/<env>/terraform.tfvars` and `terraform/env/<env>/terraform.tfvars` to match your account.
2. Run bootstrap locally:
   ```bash
   ./deploy_bootstrap.sh
   ```
3. In the HQ repo, add the required secrets / variables (see §Deployment Process A).
4. Trigger the **Apply infra** workflow from HQ → main infrastructure is provisioned.

### Subsequent app updates

- Push a `v*.*.*` tag (or run **Deploy Docker images to ECR** manually) → ECR has new image → ECS rolls out automatically.

### Subsequent infra changes

- Edit terraform in this repo → open a PR → after merge, trigger **Apply infra** from HQ.

### Monitoring DNS

After the first apply, terraform outputs `monitoring_public_ip`. Update Cloudflare DNS for `monitoring.exegide.com` to that IP (orange cloud, Flexible SSL).

---

## Troubleshooting

### Terraform init fails on backend
Confirm bootstrap ran (`aws s3 ls | grep gocyc-dev-automate`) and the bucket name matches `backend.tfbackend`.

### ECS task stuck in "Mise en service" (PROVISIONING)
Most common cause: port collision because deployment config was missing. Confirm `deployment_minimum_healthy_percent = 0` and `deployment_maximum_percent = 100` on both `aws_ecs_service` resources, and `availability_zone_rebalancing = "DISABLED"`.

### ECS task starts but app returns 500 on register/login
Migrations and seeders run only on the **admin** task (`DB_OWNER=true`, `RUN_SEEDERS=true`). If schema is missing or demo users absent, replace the admin instance to re-run entrypoint or check the admin container's logs.

### Prometheus shows targets DOWN
api / admin EC2 was replaced → private IP changed → `prometheus.yml` in S3 is stale. Re-run Apply infra; on the monitoring host run `aws s3 sync` + `docker compose restart prometheus`.

### Grafana doesn't show on `monitoring.exegide.com`
Cloudflare only proxies a fixed port set. The monitoring host serves Grafana on `:80` so it works through the orange-cloud proxy. If using Prometheus UI directly (`:9090`), switch DNS to gray cloud or hit the public IP directly.

### Loki "no data" in Grafana Explore
Promtail needs to be running on each ECS host. If api / admin EC2s were not replaced after the user_data change that introduced Promtail, they don't have it. Terminate the instance(s) so the ASG launches replacements with the new launch template.

### Permission denied on SSM `GetParameter`
Confirm the ECS task execution role's inline policy includes the new parameter ARN if you added one. The policy lives in `terraform/modules/IAM/main.tf`.

---

## Useful commands

### Terraform

```bash
terraform fmt -recursive
terraform validate
terraform plan  -var-file=env/dev/terraform.tfvars
terraform apply -var-file=env/dev/terraform.tfvars
terraform state list
```

### AWS CLI

```bash
# Get ECR image list
aws ecr describe-images --repository-name gocyc-ecr-dev-api --region eu-west-3

# ECS service status
aws ecs describe-services --cluster gocyc-dev-ecs-cluster \
  --services dev-service-api dev-service-admin --region eu-west-3

# RDS endpoint
aws rds describe-db-instances --db-instance-identifier gocyc-dev-postgres \
  --region eu-west-3 --query 'DBInstances[0].Endpoint'

# Fetch a secret
aws ssm get-parameter --name /dev/rds/db_password --with-decryption --region eu-west-3

# SSM Session Manager (no SSH keys)
aws ssm start-session --target <instance-id> --region eu-west-3
```

### On the monitoring host (via SSM)

```bash
sudo docker ps
sudo docker logs <container-name> -f
sudo curl -s http://localhost:9090/-/healthy
sudo curl -s http://localhost:3100/ready
```

---

## TODO / Future hardening

- [ ] Switch Cloudflare to Full (strict) with a Cloudflare Origin Certificate on the origin nginx
- [ ] Move ECS hosts to private subnets behind an ALB
- [ ] Restrict Prometheus UI ingress to Cloudflare IP ranges (or proxy it through Grafana only)
- [ ] DynamoDB-backed terraform state locking
- [ ] Merge the `infra-drift-detection.yml` workflow (currently on a feature branch)
- [ ] Grafana alerting rules (Prometheus thresholds + Loki error patterns)
- [ ] RDS multi-AZ + automated backups (dev runs single-AZ today)
- [ ] CloudTrail for audit logging
- [ ] MFA enforcement on the deployment IAM user

---

**Document Version:** 2.0
**Last Updated:** 2026-05-12
**Project Branch:** `main`
