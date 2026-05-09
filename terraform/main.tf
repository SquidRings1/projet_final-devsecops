terraform {
  backend "s3" {}
}

data "aws_s3_bucket" "terraform_state" {
  bucket = var.s3_bucket_name
}

module "iam" {
  source         = "./modules/IAM"
  s3_bucket_name = var.s3_bucket_name
  s3_bucket_arn  = data.aws_s3_bucket.terraform_state.arn
  aws_region     = var.s3_aws_region
}

module "network" {
  source      = "./modules/network"
  environment = var.environment
}

# module "rds" {
#   source               = "./modules/RDS"
#   db_subnet_group_name = module.network.rds_subnet_group_name
#   security_group_ids   = [module.network.rds_security_group_id]
#   db_identifier        = var.db_identifier
#   db_name              = var.db_name
# }

module "ec2" {
  source = "./modules/EC2"
  
  public_subnet_ids     = module.network.public_subnet_ids
  ec2_security_group_id = module.network.ecs_security_group_id
  environment           = var.environment
}