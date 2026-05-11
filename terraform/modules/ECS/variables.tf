variable "environment" {
  type = string
}

variable "ecr_registry_url_admin" {
  type = string
}

variable "ecr_registry_url_api" {
  type = string
}

variable "public_subnet_ids" {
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

variable "ecs_task_execution_role_arn" {
  description = "IAM role ARN used by ECS to pull images and fetch secrets"
  type        = string
}

variable "db_host" {
  type = string
}

variable "db_port" {
  type = number
}

variable "db_name" {
  type = string
}

variable "db_username" {
  type = string
}

variable "db_password_ssm_arn" {
  type = string
}

variable "app_key_api_ssm_arn" {
  type = string
}

variable "app_key_admin_ssm_arn" {
  type = string
}

variable "loki_host_ip" {
  description = "Private IP of the monitoring host where Loki accepts pushed logs on :3100"
  type        = string
}
