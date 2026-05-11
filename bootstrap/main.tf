module "s3" {
  source      = "./modules/S3"
  environment = var.environment
}

module "ECR_admin" {
  source          = "./modules/ECR"
  environment     = var.environment
  repository_name = "gocyc-ecr-${var.environment}-admin"
}

module "ECR_api" {
  source          = "./modules/ECR"
  environment     = var.environment
  repository_name = "gocyc-ecr-${var.environment}-api"
}

module "ECR_monitoring" {
  source          = "./modules/ECR"
  environment     = var.environment
  repository_name = "gocyc-ecr-${var.environment}-monitoring"
}
