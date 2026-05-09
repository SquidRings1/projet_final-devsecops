module "s3" {
  source         = "./modules/S3"
  s3_bucket_name = var.s3_bucket_name
  environment    = var.environment
}

module "iam" {
  source         = "./modules/IAM"
  s3_bucket_name = var.s3_bucket_name
  s3_bucket_arn  = module.s3.s3_bucket_arn
  aws_region     = var.s3_aws_region
}

module "network" {
  source      = "./modules/network"
  environment = var.environment
}
