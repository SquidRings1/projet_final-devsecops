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

# Fixed private IP for the monitoring host so promtail on each ECS host has
# a stable target. Picked at the high end of the ecs_public subnet 10.0.5.0/24,
# clear of AWS auto-assignments.
locals {
  monitoring_private_ip = "10.0.5.250"
}

module "ecs" {
  source                      = "./modules/ECS"
  environment                 = var.environment
  ecr_registry_url_admin      = var.ecr_registry_url_admin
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
  loki_host_ip                = local.monitoring_private_ip
}

##########################
#       Monitoring       #
##########################

# Use the same ECS-optimized Amazon Linux 2 AMI the ECS hosts use.
# Docker is pre-installed; we just add the compose plugin in user_data.
data "aws_ssm_parameter" "monitoring_ami" {
  name = "/aws/service/ecs/optimized-ami/amazon-linux-2/recommended/image_id"
}

data "aws_instances" "api_host" {
  filter {
    name   = "tag:aws:autoscaling:groupName"
    values = ["${var.environment}-ecs-asg-api"]
  }
  filter {
    name   = "instance-state-name"
    values = ["pending", "running"]
  }
  depends_on = [module.ecs]
}

data "aws_instances" "admin_host" {
  filter {
    name   = "tag:aws:autoscaling:groupName"
    values = ["${var.environment}-ecs-asg-admin"]
  }
  filter {
    name   = "instance-state-name"
    values = ["pending", "running"]
  }
  depends_on = [module.ecs]
}

module "monitoring" {
  source = "./modules/monitoring"

  environment           = var.environment
  aws_region            = var.s3_aws_region
  vpc_id                = module.network.vpc_id
  subnet_id             = module.network.public_ecs_subnet_ids[0]
  s3_bucket_name        = var.s3_bucket_name
  ami_id                = data.aws_ssm_parameter.monitoring_ami.value
  api_host_private_ip   = one(data.aws_instances.api_host.private_ips)
  admin_host_private_ip = one(data.aws_instances.admin_host.private_ips)
  private_ip            = local.monitoring_private_ip
  ecs_security_group_id = module.network.ecs_security_group_id
}

# Let prometheus on the monitoring host scrape cadvisor :8083 on the ECS hosts.
resource "aws_vpc_security_group_ingress_rule" "ecs_cadvisor_from_monitoring" {
  security_group_id            = module.network.ecs_security_group_id
  from_port                    = 8083
  to_port                      = 8083
  ip_protocol                  = "tcp"
  referenced_security_group_id = module.monitoring.monitoring_sg_id

  tags = {
    Name = "${var.environment}-ecs-cadvisor-from-monitoring"
  }
}
