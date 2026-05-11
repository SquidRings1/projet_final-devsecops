variable "environment" {
  type = string
}

variable "s3_bucket_name" {
  description = "S3 bucket name for Terraform state"
  type        = string
}

variable "s3_bucket_arn" {
  description = "ARN of the S3 bucket for Terraform state"
  type        = string
}

variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "eu-west-3"
}

variable "db_password_ssm_arn" {
  description = "SSM SecureString ARN for the DB password (granted to the ECS task execution role)"
  type        = string
}