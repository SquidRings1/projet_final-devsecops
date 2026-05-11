output "db_endpoint" {
  value = module.rds.db_endpoint
}

output "db_host" {
  value = module.rds.db_address
}

output "db_port" {
  value = module.rds.db_port
}
