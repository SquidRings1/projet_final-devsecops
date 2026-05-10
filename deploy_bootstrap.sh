#!/bin/bash
set -e

# deploy infrastrcture
cd bootstrap
terraform init
terraform apply

#terraform destroy
