variable "environment" {
  type = string
}

variable "ecr_registry_url_admin" {
  type = string
}

variable "ecr_registry_url_api" {
  type = string
}

variable "private_subnet_ids" {
  description = "Private subnets for ECS ASG"
  type        = list(string)
}

variable "ecs_security_group_id" {
  type = string
}

variable "ecs_instance_profile_arn" {
  description = "IAM instance profile ARN for ECS nodes"
  type        = string
}
