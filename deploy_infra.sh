#!/bin/bash
set -e

# deploy S3 to store tfstate during the infrastructure provisioning
# cd bootstrap
# terraform init
# terraform apply -var-file=../terraform/env/dev/terraform.tfvars -auto-approve

# deploy infrastrcture
cd terraform
terraform init -backend-config=env/dev/backend.tfbackend
terraform apply -var-file=env/dev/terraform.tfvars -auto-approve

#terraform destroy -var-file=env/dev/terraform.tfvars -auto-approve
