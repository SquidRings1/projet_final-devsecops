variable "environment" {
  type = string
}

variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "rds_subnets_cidr" {
  type    = list(string)
  default = ["10.0.1.0/24", "10.0.2.0/24"] # rds1, rds2
}

variable "ec2_subnets_cidr" {
  type    = list(string)
  default = ["10.0.3.0/24", "10.0.4.0/24"] # ec2_1, ecs2_2
}

variable "ecs_subnets_cidr" {
  type    = list(string)
  default = ["10.0.5.0/24", "10.0.6.0/24"] # ecs_1, ecs_2
}

variable "rds_azs" {
  type    = list(string)
  default = ["eu-west-3a", "eu-west-3b"] # Paris-1 and Paris-2 / inter-regional
}

variable "db_port" {
  type    = number
  default = 3306
}
