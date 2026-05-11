output "db_endpoint" {
  value = module.rds.db_endpoint
}

output "db_host" {
  value = module.rds.db_address
}

output "db_port" {
  value = module.rds.db_port
}

output "monitoring_public_ip" {
  value       = module.monitoring.monitoring_public_ip
  description = "Public IP of the prometheus+grafana host (grafana on :3000, prometheus on :9090)"
}
