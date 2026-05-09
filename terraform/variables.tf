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
