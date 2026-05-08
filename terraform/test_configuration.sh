terraform init -backend-config=env/dev/backend.tfbackend

terraform plan -var-file=env/dev/terraform.tfvars -out=tfplan

terraform validate

terraform fmt -recursive