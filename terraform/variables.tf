variable "s3_aws_region" {
  description = "AWS region where the ressource will be hosted"
  type        = string
  default     = "eu-west-3"
}

variable "s3_bucket_name" {
  description = "value"
  type        = string
  default     = null
}

variable "environment" {
  description = "Environment name (dev, prd, etc.)"
  type        = string
  default     = "dev"
}

variable "db_identifier" {
  description = "DB identifier"
  type        = string
}

variable "db_name" {
  description = "DB Instance name"
  type        = string
}

variable "db_username" {
  description = "DB master username"
  type        = string
  default     = "hq"
}

variable "ecr_registry_url_api" {
  description = "ECR registry URL where image will be pull image"
  type        = string
}

variable "ecr_registry_url_admin" {
  description = "ECR registry URL where image will be pull image"
  type        = string
}

variable "ecr_registry_url_monitoring" {
  description = "ECR registry URL for monitoring stack image"
  type        = string
}
