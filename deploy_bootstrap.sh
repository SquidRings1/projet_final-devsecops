#!/bin/bash
set -e

# deploy infrastrcture
cd bootstrap
terraform fmt
terraform init
terraform apply -var-file=env/dev/terraform.tfvars -auto-approve

#terraform destroy
