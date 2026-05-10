#!/bin/bash
set -e

cd terraform
terraform fmt
terraform init -backend-config=env/dev/backend.tfbackend
terraform apply -var-file=env/dev/terraform.tfvars -auto-approve

#terraform destroy -var-file=env/dev/terraform.tfvars -auto-approve
