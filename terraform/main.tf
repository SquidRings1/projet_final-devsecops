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
