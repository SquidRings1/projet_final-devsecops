terraform init -backend-config=env/dev/backend.tfbackend

terraform plan -out=tfplan

terraform validate

terraform fmt -recursive