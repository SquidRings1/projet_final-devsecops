# Technical Documentation - GoCyc DevSecOps Infrastructure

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

<img width="1824" height="656" alt="image" src="https://github.com/user-attachments/assets/253c3d20-3f68-4b6b-92cd-c85c7855abff" />


## Project Overview

**GoCyc DevSecOps** is a comprehensive Infrastructure-as-Code (IaC) project using Terraform to deploy and manage a containerized application infrastructure on AWS. The project follows a DevSecOps approach with emphasis on security, monitoring, and automation.

### Key Features
- **Dual-phase deployment**: Bootstrap phase (state backend setup) and main infrastructure phase
- **Multi-environment support**: Dev and production environments with separate configurations
- **Container orchestration**: Amazon ECS with EC2 launch type
- **Database**: MariaDB RDS instance with encryption
- **Monitoring**: Prometheus + Grafana + Loki stack for metrics and logging
- **Security**: IAM roles, security groups, parameter store for secrets
- **State management**: Remote state stored in S3 with versioning

---

## Architecture

### High-Level Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                         AWS Cloud                               │
├─────────────────────────────────────────────────────────────────┤
│                                                                  │
│  ┌──────────────────────────────────────────────────────────┐  │
│  │                     VPC (gocyc-vpc)                      │  │
│  │  CIDR: 10.0.0.0/16                                        │  │
│  │                                                            │  │
│  │  ┌────────────────────┐  ┌────────────────────────────┐  │  │
│  │  │  Public Subnet     │  │   Private Subnets (ECS)    │  │  │
│  │  │  (EC2 monitoring)  │  │   (ECS Cluster, Tasks)     │  │  │
│  │  └────────────────────┘  └────────────────────────────┘  │  │
│  │                                                            │  │
│  │  ┌──────────────────────────────────────────────────┐   │  │
│  │  │  Isolated Subnets (RDS)                          │   │  │
│  │  │  MariaDB Instance                                │   │  │
│  │  └──────────────────────────────────────────────────┘   │  │
│  │                                                            │  │
│  │  ┌──────────────────┐  ┌──────────────────────────────┐  │  │
│  │  │   Internet GW    │  │   NAT Gateway (optional)     │  │  │
│  │  └──────────────────┘  └──────────────────────────────┘  │  │
│  └────────────────────────────────────────────────────────────┘  │
│                                                                  │
│  ┌──────────────────────────────────────────────────────────┐  │
│  │            ECS Cluster (gocyc-ecs-cluster)              │  │
│  │  Tasks:                                                  │  │
│  │  - Service API (Laravel)   - Port 8080 → 80            │  │
│  │  - Service Admin (Laravel) - Port 8080 → 80            │  │
│  └──────────────────────────────────────────────────────────┘  │
│                                                                  │
│  ┌──────────────────────────────────────────────────────────┐  │
│  │  ECR (Elastic Container Registry)                        │  │
│  │  - gocyc-ecr-{env}-api                                  │  │
│  │  - gocyc-ecr-{env}-admin                                │  │
│  └──────────────────────────────────────────────────────────┘  │
│                                                                  │
│  ┌──────────────────────────────────────────────────────────┐  │
│  │  Monitoring Stack (EC2 instance)                         │  │
│  │  - Prometheus (metrics collection)                       │  │
│  │  - Grafana (visualization)                               │  │
│  │  - Loki (log aggregation)                                │  │
│  │  - cAdvisor (container metrics)                           │  │
│  └──────────────────────────────────────────────────────────┘  │
│                                                                  │
│  ┌──────────────────────────────────────────────────────────┐  │
│  │  Secrets Management (AWS Systems Manager Parameter Store)│  │
│  │  - Database credentials                                  │  │
│  │  - Application keys (API & Admin)                        │  │
│  └──────────────────────────────────────────────────────────┘  │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
                            │
                            ↓
            ┌───────────────────────────────┐
            │  S3 Backend (Terraform State) │
            │  - terraform.tfstate          │
            │  - Versioning enabled         │
            │  - Access logs stored         │
            └───────────────────────────────┘
```

### Deployment Flow

```
1. Bootstrap Phase
   └─ S3 bucket creation (tfstate storage)
   └─ ECR repositories creation
   └─ IAM roles and policies

2. Main Infrastructure Phase
   └─ Network setup (VPC, Subnets, Security Groups)
   └─ RDS MariaDB instance
   └─ ECS cluster and task definitions
   └─ EC2 instance for monitoring
   └─ IAM roles for ECS execution
   └─ Secrets in Parameter Store
```

---

## Infrastructure Components

### 1. **AWS ECR (Elastic Container Registry)**
- **Purpose**: Private container image registry
- **Repositories**: 
  - `gocyc-ecr-{env}-api`: API service images
  - `gocyc-ecr-{env}-admin`: Admin service images
- **Configuration**:
  - Image scanning on push enabled
  - Mutable tags
  - Environment tags

### 2. **AWS ECS (Elastic Container Service)**
- **Cluster**: `gocyc-{env}-ecs-cluster`
- **Task Definitions**:
  - **API Task** (`{env}-service-api`):
    - Memory: 1024 MB | CPU: 128 units
    - Port mapping: Container 8080 → Host 80
    - Network mode: Bridge
  - **Admin Task** (`{env}-service-admin`):
    - Memory: 256 MB | CPU: 128 units
    - Port mapping: Container 8080 → Host 80
    - Network mode: Bridge
- **Placement**: Constrained to AZs eu-west-3a, eu-west-3b

### 3. **AWS RDS (Relational Database Service)**
- **Engine**: MariaDB 11.4
- **Instance Class**: db.t3.micro
- **Storage**: 10 GB (gp2)
- **Security**:
  - Not publicly accessible
  - Storage encrypted (AWS KMS)
  - Private subnet placement
  - Security group restrictions
- **Credentials**: Managed via AWS Systems Manager Parameter Store

### 4. **AWS VPC & Networking**
- **VPC CIDR**: 10.0.0.0/16 (configurable)
- **Subnets**:
  - **Public**: EC2 monitoring instance (2 AZs)
  - **Private**: ECS container tasks (2 AZs)
  - **Isolated**: RDS database (2 AZs)
- **Internet Gateway**: For public internet access
- **NAT Gateway**: For private subnet outbound traffic (optional)

### 5. **Security Groups**
- **ECS Security Group**: Allows traffic to container ports
- **RDS Security Group**: Allows MySQL/MariaDB from ECS security group
- **Monitoring Security Group**: 
  - Port 80 (Grafana)
  - Port 9090 (Prometheus)
  - Port 3100 (Loki - internal)

### 6. **Monitoring Stack**
- **EC2 Instance** running Docker containers:
  - **Prometheus**: Metrics scraping and storage
  - **Grafana**: Metrics visualization and dashboarding
  - **Loki**: Log aggregation
  - **cAdvisor**: Container metrics exporter
- **Configuration**: Via Terraform templates (docker-compose.yml.tftpl)

### 7. **IAM & Security**
- **Terraform State Access**: 
  - Role: `terraform-execution-role`
  - Permissions: S3 bucket access, DynamoDB locking
- **ECS Task Execution Role**: 
  - CloudWatch Logs write access
  - ECR pull permissions
  - Parameter Store read access (secrets)
- **ECS Task Role**: 
  - Application-level permissions

### 8. **Secrets Management (AWS Systems Manager)**
- **Database Password**: `/{env}/rds/db_password`
- **API App Key**: `/{env}/app/api/app_key` (base64-encoded)
- **Admin App Key**: `/{env}/app/admin/app_key` (base64-encoded)
- **Security**: All secrets encrypted at rest

### 9. **S3 Backend**
- **Purpose**: Remote Terraform state storage
- **Features**:
  - Versioning enabled for state rollback
  - Private ACL (no public access)
  - Encryption enabled
  - Object ownership controls
- **Bucket Name**: `{env}-tfstate-storage`

---

## Directory Structure

```
projet_final-devsecops/
├── README.md                          # Project overview
├── TECHNICAL.md                       # This file
├── deploy_bootstrap.sh                # Bootstrap deployment script
├── deploy_infra.sh                    # Main infrastructure deployment script
│
├── bootstrap/                         # Phase 1: Infrastructure setup
│   ├── main.tf                        # Main configuration (state, secrets, modules)
│   ├── variables.tf                   # Input variables
│   ├── outputs.tf                     # Output values
│   ├── terraform.tfstate              # Local state (after first run)
│   ├── .terraform.lock.hcl            # Dependency lock file
│   │
│   ├── env/                           # Environment-specific configurations
│   │   ├── dev/
│   │   │   └── terraform.tfvars       # Dev variables (s3_bucket_name, environment)
│   │   └── prd/
│   │       └── terraform.tfvars       # Production variables
│   │
│   └── modules/
│       ├── S3/                        # S3 bucket for Terraform state
│       │   ├── main.tf
│       │   ├── variables.tf
│       │   └── outputs.tf
│       │
│       └── ECR/                       # ECR repositories
│           ├── main.tf
│           ├── variables.tf
│           └── outputs.tf
│
├── terraform/                         # Phase 2: Main infrastructure
│   ├── main.tf                        # Main configuration (remote state, modules, secrets)
│   ├── variables.tf                   # Input variables
│   ├── outputs.tf                     # Output values
│   ├── .terraform.lock.hcl            # Dependency lock file
│   │
│   ├── env/                           # Environment-specific configurations
│   │   ├── dev/
│   │   │   ├── backend.tfbackend      # S3 backend config
│   │   │   └── terraform.tfvars       # Dev variables
│   │   └── prd/
│   │       ├── backend.tfbackend      # S3 backend config
│   │       └── terraform.tfvars       # Production variables
│   │
│   └── modules/                       # Reusable infrastructure modules
│       ├── network/
│       │   ├── main.tf                # VPC, subnets, IGW, NAT
│       │   ├── variables.tf
│       │   └── outputs.tf
│       │
│       ├── IAM/
│       │   ├── main.tf                # IAM roles, policies, profiles
│       │   ├── variables.tf
│       │   └── outputs.tf
│       │
│       ├── EC2/
│       │   ├── main.tf                # EC2 instances (monitoring)
│       │   ├── variables.tf
│       │   └── outputs.tf
│       │
│       ├── ECS/
│       │   ├── main.tf                # ECS cluster, task definitions, services
│       │   ├── variables.tf
│       │   └── outputs.tf
│       │
│       ├── RDS/
│       │   ├── main.tf                # MariaDB instance
│       │   ├── variables.tf
│       │   └── outputs.tf
│       │
│       └── monitoring/
│           ├── main.tf                # Security group, provisioning
│           ├── variables.tf
│           ├── outputs.tf
│           │
│           └── files/                 # Configuration templates
│               ├── docker-compose.yml.tftpl
│               ├── prometheus/
│               │   └── prometheus.yml.tftpl
│               ├── grafana/
│               │   ├── dashboards.yml
│               │   ├── datasources.yml
│               │   └── dashboards/
│               │       └── cadvisor.json
│               └── loki/
│                   └── loki-config.yml
```

---

## Modules

### Bootstrap Modules

#### **S3 Module** (`bootstrap/modules/S3/`)
Creates the S3 bucket for Terraform remote state backend.

**Resources**:
- `aws_s3_bucket`: Main bucket
- `aws_s3_bucket_versioning`: Enable version history
- `aws_s3_bucket_acl`: Private ACL
- `aws_s3_bucket_ownership_controls`: ACL ownership
- `aws_s3_bucket_public_access_block`: Block all public access

**Variables**:
- `s3_bucket_name`: Bucket name
- `environment`: Environment tag

#### **ECR Module** (`bootstrap/modules/ECR/`)
Creates container image registries in ECR.

**Resources**:
- `aws_ecr_repository`: ECR repository with image scanning

**Variables**:
- `repository_name`: Repository name (e.g., `gocyc-ecr-dev-api`)
- `environment`: Environment tag

---

### Main Infrastructure Modules

#### **Network Module** (`terraform/modules/network/`)
Sets up VPC, subnets, and routing infrastructure.

**Resources**:
- VPC with DNS support
- Public subnets (for EC2 monitoring)
- Private subnets (for ECS)
- Isolated subnets (for RDS)
- Internet Gateway
- Route tables and routes

**Networking Layers**:
```
Public Layer (EC2 monitoring)
    ↓ NAT Gateway
Private Layer (ECS tasks)
    ↓ Private routing
Isolated Layer (RDS database)
```

#### **IAM Module** (`terraform/modules/IAM/`)
Manages identity and access control.

**Roles Created**:
1. **Terraform Execution Role**: S3 and DynamoDB access
2. **ECS Instance Role**: EC2 instance permissions
3. **ECS Task Execution Role**: CloudWatch, ECR, Parameter Store access
4. **ECS Task Role**: Application-level permissions

**Policies**:
- S3 state bucket access
- ECR pull permissions
- CloudWatch Logs write
- Parameter Store read (for secrets)
- DynamoDB locking (Terraform)

#### **EC2 Module** (`terraform/modules/EC2/`)
Provisions EC2 instances for monitoring.

**Resources**:
- EC2 instance in public subnet
- Instance profile with IAM role
- User data script for monitoring stack setup
- Security group with HTTP/HTTPS access

#### **ECS Module** (`terraform/modules/ECS/`)
Sets up container orchestration with ECS.

**Resources**:
- ECS cluster
- Task definitions (API and Admin)
- Container definitions with:
  - ECR image references
  - Port mappings (8080 → 80)
  - Environment variables
  - Secrets from Parameter Store
  - Volume definitions

**Task Specifications**:

| Component | API | Admin |
|-----------|-----|-------|
| Memory | 1024 MB | 256 MB |
| CPU | 128 units | 128 units |
| Container Port | 8080 | 8080 |
| Host Port | 80 | 80 |
| DB_OWNER | false | true |
| RUN_SEEDERS | false | true |

#### **RDS Module** (`terraform/modules/RDS/`)
Provisions managed relational database.

**Resources**:
- MariaDB RDS instance
- DB subnet group
- Database with initial schema

**Security**:
- Storage encryption enabled
- Private subnet placement
- Security group restrictions
- Strong password (32 chars, generated by Terraform)

#### **Monitoring Module** (`terraform/modules/monitoring/`)
Sets up observability stack.

**Resources**:
- Security group with Prometheus/Grafana/Loki ports
- EC2 instance configuration
- Docker Compose template upload to S3

**Stack Components**:
- **Prometheus**: Scrapes metrics from cAdvisor on ECS instances
- **Grafana**: Dashboards and visualization
- **Loki**: Log aggregation from ECS instances
- **cAdvisor**: Container metrics exporter

---

## Deployment Process

### Bootstrap Deployment (`./deploy_bootstrap.sh`)

```bash
#!/bin/bash
set -e

cd bootstrap
terraform fmt              # Format code
terraform init             # Initialize Terraform
terraform apply \
  -var-file=env/dev/terraform.tfvars \
  -auto-approve           # Deploy without approval prompt
```

**Purpose**: Creates foundational AWS resources
**Duration**: ~3-5 minutes
**Outputs**: ECR repositories, S3 backend bucket

### Main Infrastructure Deployment (`./deploy_infra.sh`)

```bash
#!/bin/bash
set -e

cd terraform
terraform fmt              # Format code
terraform init \
  -backend-config=env/dev/backend.tfbackend  # Configure S3 backend
terraform apply \
  -var-file=env/dev/terraform.tfvars \
  -auto-approve           # Deploy without approval prompt
```

**Purpose**: Deploys full infrastructure (VPC, ECS, RDS, monitoring)
**Duration**: ~15-20 minutes
**Outputs**: ECS cluster, RDS endpoint, monitoring instance IPs

---

## Environment Configuration

### File: `bootstrap/env/dev/terraform.tfvars`
```hcl
environment    = "dev"
s3_bucket_name = "gocyc-tfstate-dev-<random>"
```

### File: `terraform/env/dev/terraform.tfvars`
Contains all infrastructure variables:
- VPC CIDR blocks
- Subnet CIDRs
- Availability zones
- Database identifiers and names
- ECR registry URLs
- Instance types

### File: `terraform/env/dev/backend.tfbackend`
Configures remote state backend:
```hcl
bucket         = "gocyc-tfstate-dev-<random>"
key            = "terraform.tfstate"
region         = "eu-west-3"
encrypt        = true
dynamodb_table = "terraform-locks"
```

---

## Security Considerations

### 1. **Secrets Management**
✓ Database passwords generated with 32 characters (no special chars for compatibility)
✓ All secrets stored in AWS Systems Manager Parameter Store
✓ Encrypted with AWS KMS (default encryption)
✓ Accessed only by ECS tasks with proper IAM roles
✓ Application keys base64-encoded per service

### 2. **Network Security**
✓ RDS in isolated subnets (no direct internet access)
✓ ECS tasks in private subnets with NAT gateway for outbound
✓ Public subnets only for monitoring/bastion (optional)
✓ Security groups implement least privilege
✓ No default SSH access; use AWS Systems Manager Session Manager

### 3. **IAM Security**
✓ Principle of least privilege implemented
✓ Separate roles for different components
✓ No root AWS account credentials used
✓ MFA recommended for human access
✓ Service roles restrict API actions

### 4. **Data Security**
✓ RDS storage encryption enabled (AWS KMS)
✓ S3 state bucket versioning for audit trail
✓ Terraform state contains sensitive data - access control critical
✓ Application data encrypted in transit (TLS/SSL)

### 5. **Compliance & Auditing**
✓ CloudTrail logging recommended for AWS API calls
✓ CloudWatch Logs for application and system logs
✓ Terraform state changes tracked via S3 versioning
✓ Regular backup strategy for RDS

---

## Networking

### VPC Architecture

| Layer | Purpose | CIDR | Subnets | Route |
|-------|---------|------|---------|-------|
| Public | EC2 monitoring | 10.0.1.0/24, 10.0.2.0/24 | 2 AZs | IGW → 0.0.0.0/0 |
| Private | ECS tasks | 10.0.3.0/24, 10.0.4.0/24 | 2 AZs | NAT → 0.0.0.0/0 |
| Isolated | RDS database | 10.0.5.0/24, 10.0.6.0/24 | 2 AZs | None (local only) |

### Security Group Rules

**ECS Security Group**:
```
Ingress:
  - TCP 80 from 0.0.0.0/0 (HTTP)
  - TCP 443 from 0.0.0.0/0 (HTTPS)
  - TCP 3100 from monitoring SG (Loki)

Egress:
  - All traffic allowed
```

**RDS Security Group**:
```
Ingress:
  - TCP 3306 from ECS SG (MariaDB)

Egress:
  - All traffic allowed (for maintenance)
```

**Monitoring Security Group**:
```
Ingress:
  - TCP 80 from 0.0.0.0/0 (Grafana HTTP)
  - TCP 9090 from 0.0.0.0/0 (Prometheus)
  - TCP 3100 from 0.0.0.0/0 (Loki)

Egress:
  - TCP 9338 to ECS SG (cAdvisor metrics)
  - All traffic allowed
```

---

## Monitoring & Logging

### Metrics Collection
- **cAdvisor** runs on each ECS instance
- **Prometheus** scrapes metrics every 15-30 seconds
- **Grafana** provides visualization dashboard
- **Cadvisor.json** dashboard pre-configured

### Log Aggregation
- **Promtail** agents on ECS instances forward logs to **Loki**
- **Loki** centralized log storage
- **Grafana** explores logs via LogQL queries
- CloudWatch Logs streams from ECS task containers

### Available Metrics
- CPU usage per container
- Memory usage per container
- Network I/O statistics
- Disk usage
- Application logs with labels (container, pod, namespace)

### Grafana Access
- **URL**: `http://<monitoring-instance-ip>`
- **Default Datasource**: Prometheus (localhost:9090)
- **Logs Source**: Loki
- **Dashboards**: Pre-configured with container metrics

---

## Prerequisites

### Local Machine
- **Terraform**: v1.0 or higher
- **AWS CLI**: v2.x
- **Git**: For version control
- **Bash**: Shell interpreter
- **jq**: JSON query tool (optional, for parsing outputs)

### AWS Account
- Valid AWS account with sufficient permissions
- AWS credentials configured locally:
  ```bash
  aws configure
  # Or set environment variables:
  export AWS_ACCESS_KEY_ID=<your-key>
  export AWS_SECRET_ACCESS_KEY=<your-secret>
  export AWS_DEFAULT_REGION=eu-west-3
  ```

### Permissions Required
- EC2 (instances, security groups)
- VPC (subnets, route tables, internet gateway, NAT)
- RDS (database instances, parameter groups)
- ECS (clusters, task definitions, services)
- IAM (roles, policies, instance profiles)
- S3 (bucket creation, versioning)
- ECR (repositories)
- KMS (encryption keys)
- Systems Manager (Parameter Store)
- CloudWatch (logs, optional)

---

## Deployment Guide

### Step 1: Configure Environment Variables

```bash
cd projet_final-devsecops

# Edit bootstrap variables
vim bootstrap/env/dev/terraform.tfvars
# Set: environment = "dev"
#      s3_bucket_name = "gocyc-tfstate-dev-$(date +%s)"

# Edit main infrastructure variables
vim terraform/env/dev/terraform.tfvars
# Set database identifiers, instance types, etc.
```

### Step 2: Initialize AWS CLI

```bash
aws configure
# Enter: AWS Access Key ID
#        AWS Secret Access Key
#        Default region: eu-west-3
#        Default output format: json
```

### Step 3: Deploy Bootstrap Infrastructure

```bash
chmod +x deploy_bootstrap.sh
./deploy_bootstrap.sh
```

**Expected Outputs**:
- ECR repositories created
- S3 bucket for Terraform state created
- IAM roles initialized

**Verify**:
```bash
aws ecr describe-repositories --region eu-west-3
aws s3 ls | grep gocyc-tfstate
```

### Step 4: Update Backend Configuration

Update `terraform/env/dev/backend.tfbackend` with:
```hcl
bucket = "gocyc-tfstate-dev-<generated-timestamp>"
```

### Step 5: Deploy Main Infrastructure

```bash
chmod +x deploy_infra.sh
./deploy_infra.sh
```

**Expected Outputs**:
- VPC and subnets created
- ECS cluster deployed
- RDS database initialized
- Monitoring EC2 instance running

**Verify**:
```bash
# Check ECS cluster
aws ecs list-clusters --region eu-west-3

# Check RDS instance
aws rds describe-db-instances --region eu-west-3

# Check EC2 instance
aws ec2 describe-instances --region eu-west-3
```

### Step 6: Configure Applications

1. **Push images to ECR**:
```bash
aws ecr get-login-password --region eu-west-3 | \
  docker login --username AWS --password-stdin <account-id>.dkr.ecr.eu-west-3.amazonaws.com

docker build -t gocyc-api:latest .
docker tag gocyc-api:latest <account-id>.dkr.ecr.eu-west-3.amazonaws.com/gocyc-ecr-dev-api:latest
docker push <account-id>.dkr.ecr.eu-west-3.amazonaws.com/gocyc-ecr-dev-api:latest
```

2. **Create ECS services**:
```bash
# Create services to run task definitions (manual or via Terraform)
aws ecs create-service \
  --cluster gocyc-dev-ecs-cluster \
  --service-name api-service \
  --task-definition dev-service-api:1 \
  --desired-count 1 \
  --region eu-west-3
```

3. **Access Grafana**:
- Get monitoring instance IP: `aws ec2 describe-instances --region eu-west-3`
- Open browser: `http://<instance-ip>`
- View metrics and logs

---

## Troubleshooting

### Issue: Terraform Init Fails

**Symptom**: `Error: error reading S3 Bucket in account 123456789012: NotFound`

**Solution**:
1. Ensure bootstrap phase completed successfully
2. Verify S3 bucket exists: `aws s3 ls`
3. Check bucket name matches in `backend.tfbackend`
4. Verify IAM permissions for S3

### Issue: ECS Task Fails to Start

**Symptom**: Task status = STOPPED, exit code 128

**Solution**:
1. Check CloudWatch Logs:
   ```bash
   aws logs tail /ecs/dev-service-api --follow
   ```
2. Verify ECR image exists and is accessible:
   ```bash
   aws ecr describe-images --repository-name gocyc-ecr-dev-api
   ```
3. Check ECS Task Execution Role permissions
4. Verify database connectivity from task

### Issue: RDS Connection Timeout

**Symptom**: `ERROR 2003 (HY000): Can't connect to MySQL server (10060)`

**Solution**:
1. Verify RDS security group allows inbound from ECS security group
2. Check RDS is in correct subnet
3. Verify database credentials in Parameter Store
4. Test connectivity from ECS task:
   ```bash
   # SSH to ECS instance
   mysql -h <rds-endpoint> -u hq -p
   ```

### Issue: Monitoring Stack Not Running

**Symptom**: Can't access Grafana on monitoring instance

**Solution**:
1. SSH to monitoring instance
2. Check Docker containers: `docker ps`
3. View monitoring logs: `docker logs <container-id>`
4. Verify security group allows port 80, 9090
5. Check instance has internet access for docker-compose pulls

### Issue: Terraform State Lock

**Symptom**: `Error: Error acquiring the lock`

**Solution**:
1. Check DynamoDB table: `aws dynamodb list-tables`
2. Remove stale lock:
   ```bash
   aws dynamodb delete-item \
     --table-name terraform-locks \
     --key '{"LockID": {"S": "<bucket>/<key>"}}' \
     --region eu-west-3
   ```
3. Retry terraform operation

### Issue: Permission Denied on Secrets

**Symptom**: `An error occurred (AccessDenied) when calling the GetParameter operation`

**Solution**:
1. Verify ECS Task Execution Role has SSM permissions
2. Check Parameter names match exactly (case-sensitive)
3. Verify KMS key permissions if using custom key
4. Test directly:
   ```bash
   aws ssm get-parameter --name /dev/rds/db_password --with-decryption
   ```

---

## Useful Commands

### Terraform Commands
```bash
# Format all Terraform files
terraform fmt -recursive

# Validate configuration
terraform validate

# Plan changes without applying
terraform plan -var-file=env/dev/terraform.tfvars

# Apply with approval
terraform apply -var-file=env/dev/terraform.tfvars

# Destroy infrastructure
terraform destroy -var-file=env/dev/terraform.tfvars

# View state
terraform state show <resource>
terraform state list
```

### AWS CLI Commands
```bash
# List ECR repositories
aws ecr describe-repositories --region eu-west-3

# View ECS cluster details
aws ecs describe-clusters --clusters gocyc-dev-ecs-cluster --region eu-west-3

# List ECS tasks
aws ecs list-tasks --cluster gocyc-dev-ecs-cluster --region eu-west-3

# View task logs
aws logs tail /ecs/<service-name> --follow --region eu-west-3

# Get RDS endpoint
aws rds describe-db-instances --query 'DBInstances[0].Endpoint' --region eu-west-3

# Retrieve secrets
aws ssm get-parameter --name /dev/rds/db_password --with-decryption --region eu-west-3
```

### Docker Commands (Monitoring Instance)
```bash
# SSH to monitoring instance
ssh -i <key.pem> ec2-user@<instance-ip>

# View running containers
docker ps

# View container logs
docker logs <container-id> -f

# Access Prometheus
curl http://localhost:9090

# Access Grafana
curl http://localhost:3000

# Access Loki
curl http://localhost:3100/loki/api/v1/status/buildinfo
```

---

## TODO Items

- [ ] Add AWS Lambda for initial ECR image pull (replaces manual docker push)
- [ ] Implement GitHub Actions CI/CD pipeline
- [ ] Add DynamoDB auto-scaling configuration
- [ ] Implement Terraform module registry publishing
- [ ] Add automated backup strategy for RDS
- [ ] Create Disaster Recovery (DR) plan
- [ ] Implement cost optimization tags and budgets
- [ ] Add multi-region deployment support
- [ ] Create runbooks for operational procedures
- [ ] Implement automated security scanning (Trivy for images)

---

## Additional Resources

### Documentation
- [Terraform AWS Provider](https://registry.terraform.io/providers/hashicorp/aws/latest/docs)
- [AWS ECS Best Practices](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/)
- [MariaDB Documentation](https://mariadb.com/docs/)
- [Prometheus Documentation](https://prometheus.io/docs/)
- [Grafana Documentation](https://grafana.com/docs/grafana/latest/)
- [Loki Documentation](https://grafana.com/docs/loki/latest/)

### Architecture References
- [AWS Well-Architected Framework](https://aws.amazon.com/architecture/well-architected/)
- [DevSecOps Best Practices](https://owasp.org/www-project-devsecops-guideline/)
- [Container Security Guidelines](https://cheatsheetseries.owasp.org/cheatsheets/Container_Security_Cheat_Sheet.html)

---

## Support & Contact

For issues or questions:
1. Check the Troubleshooting section
2. Review AWS documentation
3. Check Terraform registry documentation
4. Review CloudWatch Logs for detailed error messages

---

**Document Version**: 1.0  
**Last Updated**: May 12, 2026  
**Project Branch**: ECS-patch
