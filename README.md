# GoCyc DevSecOps Infrastructure

[![Repository](https://img.shields.io/badge/repo-SquidRings1%2Fprojet_final--devsecops-blue)](https://github.com/SquidRings1/projet_final-devsecops)
[![Branch](https://img.shields.io/badge/branch-ECS--patch-green)](https://github.com/SquidRings1/projet_final-devsecops/tree/ECS-patch)

A production-grade Infrastructure-as-Code (IaC) project implementing a comprehensive DevSecOps infrastructure on AWS. This repository contains Terraform configurations for deploying containerized Laravel applications with complete monitoring, logging, and security controls.

## 📋 Table of Contents

- [Overview](#overview)
- [Quick Start](#quick-start)
- [Key Features](#key-features)
- [Architecture](#architecture)
- [Project Structure](#project-structure)
- [Prerequisites](#prerequisites)
- [Deployment](#deployment)
- [Documentation](#documentation)
- [Monitoring & Logging](#monitoring--logging)
- [Security](#security)
- [Troubleshooting](#troubleshooting)
- [Roadmap](#roadmap)
- [Contributing](#contributing)

---

## Overview

GoCyc DevSecOps is a complete infrastructure platform for deploying containerized applications on AWS using Terraform. It includes:

- **Container Orchestration**: Amazon ECS with EC2 launch type
- **Database Management**: Secure MariaDB RDS instance
- **Observability Stack**: Prometheus, Grafana, and Loki for metrics and logs
- **Security**: IAM roles, encrypted secrets, private networks
- **Infrastructure-as-Code**: Fully reproducible Terraform configurations
- **Multi-Environment Support**: Separate dev and production configurations

### Key Technologies

| Component | Technology | Version |
|-----------|-----------|---------|
| IaC | Terraform | v1.0+ |
| Container Registry | AWS ECR | - |
| Container Orchestration | AWS ECS | EC2 Launch Type |
| Database | MariaDB | 11.4 |
| Metrics | Prometheus | Latest |
| Visualization | Grafana | Latest |
| Logs | Loki | Latest |
| Cloud Provider | AWS | eu-west-3 |

---

## Quick Start

### 1️⃣ Prerequisites

```bash
# Verify installations
terraform version          # v1.0+
aws --version             # v2.x+
git --version
```

For detailed prerequisites, see [Prerequisites Section](#prerequisites)

### 2️⃣ Configure AWS Credentials

```bash
aws configure
# Enter your AWS Access Key ID, Secret Access Key, and set region to eu-west-3
```

### 3️⃣ Deploy Bootstrap Infrastructure

```bash
./deploy_bootstrap.sh
# Creates: S3 backend, ECR repositories, IAM roles
# Duration: 3-5 minutes
```

### 4️⃣ Deploy Main Infrastructure

```bash
./deploy_infra.sh
# Creates: VPC, ECS, RDS, Monitoring stack
# Duration: 15-20 minutes
```

### 5️⃣ Access Your Infrastructure

```bash
# Get Grafana IP
aws ec2 describe-instances --region eu-west-3 --query 'Reservations[0].Instances[0].PublicIpAddress'

# Open browser: http://<monitoring-ip>
```

For step-by-step deployment guide, see [**TECHNICAL.md → Deployment Guide**](TECHNICAL.md#deployment-guide)

---

## Key Features

### 🏗️ Infrastructure

- **Multi-layer Networking**: Public, private, and isolated subnets across 2 availability zones
- **High Availability**: Distributed across multiple AZs for fault tolerance
- **Secure Connectivity**: NAT gateways for private outbound access
- **Flexible Scaling**: Ready for auto-scaling group configuration

### 📦 Container Management

- **ECR Registries**: Separate repositories for API and Admin services
- **Image Scanning**: Automatic scanning on push for vulnerabilities
- **Task Definitions**: Pre-configured for Laravel applications
- **Port Mapping**: Container 8080 → Host 80 (bridge networking)

### 🗄️ Database

- **Managed RDS**: MariaDB 11.4 with automatic maintenance
- **Encryption**: Storage encryption enabled with AWS KMS
- **Isolation**: Database in private, isolated subnets
- **Backup**: Automated snapshots for disaster recovery

### 📊 Monitoring & Observability

- **Metrics**: Prometheus scrapes container and system metrics
- **Visualization**: Pre-configured Grafana dashboards
- **Logs**: Loki aggregates logs from all containers
- **cAdvisor**: Container runtime metrics collection

### 🔒 Security

- **Secrets Management**: AWS Systems Manager Parameter Store for credentials
- **IAM Roles**: Principle of least privilege for all services
- **Encryption**: In-transit (TLS) and at-rest (KMS)
- **Network Isolation**: Security groups implement defense in depth

### 🔄 State Management

- **Remote State**: Terraform state stored in encrypted S3
- **Versioning**: State history for rollback capability
- **Locking**: DynamoDB-based state locking for team collaboration

---

## Architecture

### System Architecture

```
┌─────────────────────────────────────────────────────┐
│                    AWS Cloud                         │
│  ┌──────────────────────────────────────────────┐  │
│  │              VPC (10.0.0.0/16)               │  │
│  │                                               │  │
│  │  Public: EC2 Monitoring                      │  │
│  │  Private: ECS Container Tasks                │  │
│  │  Isolated: MariaDB RDS                       │  │
│  │                                               │  │
│  │  ┌──────────────────────────────────────┐   │  │
│  │  │  ECS Cluster                         │   │  │
│  │  │  ├─ Service API (Laravel)            │   │  │
│  │  │  └─ Service Admin (Laravel)          │   │  │
│  │  └──────────────────────────────────────┘   │  │
│  │                                               │  │
│  │  ┌──────────────────────────────────────┐   │  │
│  │  │  Monitoring Stack (EC2)              │   │  │
│  │  │  ├─ Prometheus (metrics)             │   │  │
│  │  │  ├─ Grafana (dashboards)             │   │  │
│  │  │  └─ Loki (logs)                      │   │  │
│  │  └──────────────────────────────────────┘   │  │
│  │                                               │  │
│  │  ┌──────────────────────────────────────┐   │  │
│  │  │  MariaDB RDS Instance                │   │  │
│  │  └──────────────────────────────────────┘   │  │
│  └──────────────────────────────────────────────┘  │
│           ↓                                         │
│  ┌──────────────────────────────────────────────┐  │
│  │  S3 Backend (Terraform State)                │  │
│  └──────────────────────────────────────────────┘  │
└─────────────────────────────────────────────────────┘
```

For detailed architecture diagrams, see [**TECHNICAL.md → Architecture**](TECHNICAL.md#architecture)

---

## Project Structure

```
projet_final-devsecops/
├── README.md                    # This file
├── TECHNICAL.md                 # Comprehensive technical documentation
├── deploy_bootstrap.sh          # Bootstrap phase deployment script
├── deploy_infra.sh              # Main infrastructure deployment script
│
├── bootstrap/                   # Phase 1: State backend & core resources
│   ├── main.tf                  # S3 backend, ECR, IAM roles
│   ├── variables.tf             # Input variables
│   ├── outputs.tf               # Output values
│   ├── env/
│   │   ├── dev/terraform.tfvars
│   │   └── prd/terraform.tfvars
│   └── modules/
│       ├── S3/                  # S3 bucket for state
│       └── ECR/                 # ECR repositories
│
└── terraform/                   # Phase 2: Main infrastructure
    ├── main.tf                  # Main configuration & modules
    ├── variables.tf             # Input variables
    ├── outputs.tf               # Output values
    ├── env/
    │   ├── dev/
    │   │   ├── backend.tfbackend
    │   │   └── terraform.tfvars
    │   └── prd/
    │       ├── backend.tfbackend
    │       └── terraform.tfvars
    └── modules/
        ├── network/             # VPC, subnets, routing
        ├── IAM/                 # Roles, policies, profiles
        ├── EC2/                 # Monitoring instance
        ├── ECS/                 # Cluster, task definitions
        ├── RDS/                 # MariaDB database
        └── monitoring/          # Prometheus, Grafana, Loki
```

For complete directory structure, see [**TECHNICAL.md → Directory Structure**](TECHNICAL.md#directory-structure)

---

## Prerequisites

### Required Tools

- **Terraform**: v1.0 or higher ([Install](https://www.terraform.io/downloads))
- **AWS CLI**: v2.x ([Install](https://aws.amazon.com/cli/))
- **Git**: For version control
- **Bash**: Shell interpreter

### AWS Account Setup

1. Create AWS account or use existing one
2. Generate Access Key and Secret Key
3. Configure AWS CLI:
   ```bash
   aws configure
   # Region: eu-west-3
   # Output: json
   ```

### AWS Permissions Required

- EC2, VPC, Subnets, Security Groups
- RDS (MariaDB)
- ECS, ECR
- IAM (Roles, Policies, Instance Profiles)
- S3, KMS, Systems Manager
- CloudWatch Logs

For detailed prerequisites, see [**TECHNICAL.md → Prerequisites**](TECHNICAL.md#prerequisites)

---

## Deployment

### One-Command Deployment (Recommended)

```bash
# Step 1: Bootstrap
./deploy_bootstrap.sh

# Step 2: Main Infrastructure  
./deploy_infra.sh
```

### Manual Deployment

```bash
# Bootstrap Phase
cd bootstrap
terraform fmt
terraform init
terraform apply -var-file=env/dev/terraform.tfvars -auto-approve

# Main Infrastructure Phase
cd ../terraform
terraform fmt
terraform init -backend-config=env/dev/backend.tfbackend
terraform apply -var-file=env/dev/terraform.tfvars -auto-approve
```

### Verify Deployment

```bash
# Check ECS cluster
aws ecs list-clusters --region eu-west-3

# Check RDS instance
aws rds describe-db-instances --region eu-west-3

# Check EC2 instances
aws ec2 describe-instances --region eu-west-3
```

For detailed deployment steps, see [**TECHNICAL.md → Deployment Guide**](TECHNICAL.md#deployment-guide)

---

## Documentation

This repository includes comprehensive documentation:

| Document | Purpose | Link |
|----------|---------|------|
| **TECHNICAL.md** | Complete technical reference | [View](TECHNICAL.md) |
| **Architecture** | System design & diagrams | [View](TECHNICAL.md#architecture) |
| **Modules** | Detailed module documentation | [View](TECHNICAL.md#modules) |
| **Deployment** | Step-by-step deployment guide | [View](TECHNICAL.md#deployment-guide) |
| **Troubleshooting** | Common issues & solutions | [View](TECHNICAL.md#troubleshooting) |
| **Commands Reference** | Useful Terraform & AWS CLI commands | [View](TECHNICAL.md#useful-commands) |

### Quick Navigation

- 🏗️ **Infrastructure Components**: [TECHNICAL.md → Infrastructure Components](TECHNICAL.md#infrastructure-components)
- 🔧 **Modules Deep Dive**: [TECHNICAL.md → Modules](TECHNICAL.md#modules)
- 🔒 **Security**: [TECHNICAL.md → Security Considerations](TECHNICAL.md#security-considerations)
- 🌐 **Networking**: [TECHNICAL.md → Networking](TECHNICAL.md#networking)
- 📊 **Monitoring**: [TECHNICAL.md → Monitoring & Logging](TECHNICAL.md#monitoring--logging)

---

## Monitoring & Logging

### Access Grafana Dashboard

```bash
# Get monitoring instance public IP
aws ec2 describe-instances \
  --region eu-west-3 \
  --filters "Name=tag:Name,Values=*monitoring*" \
  --query 'Reservations[0].Instances[0].PublicIpAddress'

# Open in browser: http://<instance-ip>
```

### Available Dashboards

- **Container Metrics**: CPU, Memory, Network I/O
- **System Metrics**: Node CPU, Memory, Disk
- **Application Logs**: All container logs via Loki

### Prometheus & Loki

- **Prometheus UI**: `http://<instance-ip>:9090`
- **Loki API**: `http://<instance-ip>:3100`

For monitoring details, see [**TECHNICAL.md → Monitoring & Logging**](TECHNICAL.md#monitoring--logging)

---

## Security

### Key Security Features

✅ **Secrets Management**: AWS Systems Manager Parameter Store
✅ **Encryption**: KMS encryption for RDS and secrets
✅ **Network Isolation**: Private subnets for ECS and RDS
✅ **IAM Policies**: Least privilege principle implemented
✅ **Image Scanning**: ECR scan on push enabled
✅ **State Locking**: DynamoDB-based Terraform state locking
✅ **Audit Trail**: S3 versioning for state history

### Best Practices

1. **Never commit secrets** to version control
2. **Use IAM roles** instead of access keys
3. **Enable MFA** for AWS account access
4. **Rotate credentials** regularly
5. **Monitor CloudTrail** for API access
6. **Review Security Groups** regularly

For security details, see [**TECHNICAL.md → Security Considerations**](TECHNICAL.md#security-considerations)

---

## Troubleshooting

### Common Issues

| Issue | Solution | Details |
|-------|----------|---------|
| Terraform init fails | Check S3 bucket exists | [TECHNICAL.md](TECHNICAL.md#issue-terraform-init-fails) |
| ECS task fails to start | Check CloudWatch Logs | [TECHNICAL.md](TECHNICAL.md#issue-ecs-task-fails-to-start) |
| Can't access RDS | Check security groups | [TECHNICAL.md](TECHNICAL.md#issue-rds-connection-timeout) |
| Grafana not accessible | Check monitoring instance | [TECHNICAL.md](TECHNICAL.md#issue-monitoring-stack-not-running) |
| State lock stuck | Remove DynamoDB entry | [TECHNICAL.md](TECHNICAL.md#issue-terraform-state-lock) |

For all troubleshooting steps, see [**TECHNICAL.md → Troubleshooting**](TECHNICAL.md#troubleshooting)

---

## Roadmap

### Planned 📋
- [ ] DynamoDB for the S3
- [ ] Automated RDS backup strategy
- [ ] Multi-region deployment support
- [ ] Cost optimization with budgets and alerts

For full roadmap, see [**TECHNICAL.md → TODO Items**](TECHNICAL.md#todo-items)

---

## Environment Configurations

### Development Environment

```bash
# Deploy to dev
export ENV=dev
./deploy_bootstrap.sh
./deploy_infra.sh
```

Configuration: `bootstrap/env/dev/terraform.tfvars`

### Production Environment

```bash
# Deploy to production
export ENV=prd
# Edit terraform.tfvars to use production values
./deploy_bootstrap.sh
./deploy_infra.sh
```

Configuration: `bootstrap/env/prd/terraform.tfvars`

---

## Useful Commands

### Terraform

```bash
# Validate configuration
terraform validate

# Plan changes
terraform plan -var-file=env/dev/terraform.tfvars

# Apply changes
terraform apply -var-file=env/dev/terraform.tfvars

# Destroy infrastructure
terraform destroy -var-file=env/dev/terraform.tfvars
```

### AWS CLI

```bash
# List ECR repositories
aws ecr describe-repositories --region eu-west-3

# View ECS cluster
aws ecs describe-clusters --clusters gocyc-dev-ecs-cluster --region eu-west-3

# Get RDS endpoint
aws rds describe-db-instances --query 'DBInstances[0].Endpoint' --region eu-west-3

# View application logs
aws logs tail /ecs/dev-service-api --follow --region eu-west-3
```

For more commands, see [**TECHNICAL.md → Useful Commands**](TECHNICAL.md#useful-commands)

---

## Contributing

### Development Workflow

1. Create feature branch: `git checkout -b feature/my-feature`
2. Make changes and test locally
3. Format Terraform: `terraform fmt -recursive`
4. Validate: `terraform validate`
5. Commit: `git commit -am "Add my feature"`
6. Push: `git push origin feature/my-feature`
7. Create Pull Request

### Code Standards

- Use consistent formatting: `terraform fmt`
- Add descriptive comments for complex resources
- Update documentation when making changes
- Test in dev environment before production

---

## Support

### Getting Help

1. Check [Troubleshooting Section](#troubleshooting)
2. Review [TECHNICAL.md](TECHNICAL.md) documentation
3. Check AWS documentation for specific services
4. Review Terraform registry documentation

### References

- [Terraform AWS Provider](https://registry.terraform.io/providers/hashicorp/aws/latest/docs)
- [AWS Documentation](https://docs.aws.amazon.com/)
- [Prometheus Documentation](https://prometheus.io/docs/)
- [Grafana Documentation](https://grafana.com/docs/grafana/latest/)


---

## Project Information

- **Repository**: [SquidRings1/projet_final-devsecops](https://github.com/SquidRings1/projet_final-devsecops)
- **Current Branch**: ECS-patch
- **Default Branch**: main
- **AWS Region**: eu-west-3 (Paris)
- **Last Updated**: May 12, 2026

---

**📖 For comprehensive technical details, see [TECHNICAL.md](TECHNICAL.md)**