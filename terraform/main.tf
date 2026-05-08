module "s3" {
  source         = "./modules/S3"
  s3_bucket_name = var.s3_bucket_name
}

# module "iam" {
#   source = "./modules/IAM"
#   s3_bucket_name = var.s3_bucket_name
# }