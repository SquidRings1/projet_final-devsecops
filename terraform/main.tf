terraform {
  backend "s3" {}
}

data "aws_s3_bucket" "terraform_state" {
  bucket = var.s3_bucket_name
}

resource "random_password" "db" {
  length  = 32
  special = false
}

resource "aws_ssm_parameter" "db_password" {
  name  = "/${var.environment}/rds/db_password"
  type  = "SecureString"
  value = random_password.db.result
}

# Laravel APP_KEY: base64-encoded 32 random bytes, prefixed with "base64:".
# Separate keys per service so admin and api don't share session encryption.
resource "random_password" "app_key_api" {
  length  = 32
  special = false
}

resource "random_password" "app_key_admin" {
  length  = 32
  special = false
}

resource "aws_ssm_parameter" "app_key_api" {
  name  = "/${var.environment}/app/api/app_key"
  type  = "SecureString"
  value = "base64:${base64encode(random_password.app_key_api.result)}"
}

resource "aws_ssm_parameter" "app_key_admin" {
  name  = "/${var.environment}/app/admin/app_key"
  type  = "SecureString"
  value = "base64:${base64encode(random_password.app_key_admin.result)}"
}

module "iam" {
  source                = "./modules/IAM"
  s3_bucket_name        = var.s3_bucket_name
  s3_bucket_arn         = data.aws_s3_bucket.terraform_state.arn
  aws_region            = var.s3_aws_region
  environment           = var.environment
  db_password_ssm_arn   = aws_ssm_parameter.db_password.arn
  app_key_api_ssm_arn   = aws_ssm_parameter.app_key_api.arn
  app_key_admin_ssm_arn = aws_ssm_parameter.app_key_admin.arn
}

module "network" {
  source      = "./modules/network"
  environment = var.environment
}

module "rds" {
  source               = "./modules/RDS"
  db_subnet_group_name = module.network.rds_subnet_group_name
  security_group_ids   = [module.network.rds_security_group_id]
  db_identifier        = var.db_identifier
  db_name              = var.db_name
  db_username          = var.db_username
  db_password          = random_password.db.result
}

module "ecs" {
  source                      = "./modules/ECS"
  environment                 = var.environment
  ecr_registry_url_admin      = var.ecr_registry_url_admin
  ecr_registry_url_monitoring = var.ecr_registry_url_monitoring
  ecr_registry_url_api        = var.ecr_registry_url_api
  public_subnet_ids           = module.network.public_ecs_subnet_ids
  ecs_security_group_id       = module.network.ecs_security_group_id
  ecs_instance_profile_arn    = module.iam.ecs_instance_profile_arn
  ecs_task_execution_role_arn = module.iam.ecs_task_execution_role_arn
  db_host                     = module.rds.db_address
  db_port                     = module.rds.db_port
  db_name                     = var.db_name
  db_username                 = var.db_username
  db_password_ssm_arn         = aws_ssm_parameter.db_password.arn
  app_key_api_ssm_arn         = aws_ssm_parameter.app_key_api.arn
  app_key_admin_ssm_arn       = aws_ssm_parameter.app_key_admin.arn
}
