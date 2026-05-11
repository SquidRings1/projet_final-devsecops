variable "environment" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "subnet_id" {
  description = "Public subnet to launch the monitoring host into"
  type        = string
}

variable "api_host_private_ip" {
  description = "Private IP of the api ECS host (where cadvisor runs)"
  type        = string
}

variable "admin_host_private_ip" {
  description = "Private IP of the admin ECS host (where cadvisor runs)"
  type        = string
}

variable "ami_id" {
  description = "AMI id for the monitoring host (Amazon Linux 2023 recommended)"
  type        = string
}

variable "grafana_admin_password" {
  type      = string
  sensitive = true
  default   = "admin"
}
