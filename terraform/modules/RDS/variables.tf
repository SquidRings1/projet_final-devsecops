variable "db_identifier" {
  description = "DB Identifier"
  type        = string
}

variable "db_name" {
  description = "DB Instance name"
  type        = string
}

variable "db_subnet_group_name" {
  type = string
}

variable "security_group_ids" {
  type = list(string)
}

variable "db_username" {
  type = string
}

variable "db_password" {
  type      = string
  sensitive = true
}
