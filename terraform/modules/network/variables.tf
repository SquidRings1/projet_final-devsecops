variable "environment" {
  type = string
}

variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "rds_subnet_cidr" {
  type    = string
  default = "10.0.1.0/24"
}

variable "db_port" {
  type    = string
  default = "5432"
}
