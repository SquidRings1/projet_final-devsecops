variable "environment" {
  type = string
}

variable "ecr_registry_url" {
  type = string
}

variable "private_subnet_ids" {
  description = "Private subnets for ECS ASG"
  type        = list(string)
}

variable "ecs_security_group_id" {
  type = string
}

variable "launch_template_id" {
  description = "Launch template ID from EC2 module"
  type        = string
}

variable "ecs_instance_profile_arn" {
  description = "IAM instance profile ARN for ECS nodes"
  type        = string
}