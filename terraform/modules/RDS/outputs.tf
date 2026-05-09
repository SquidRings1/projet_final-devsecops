output "db_identifier" {
  description = "The DB Identifier"
  value = aws_db_instance.default.identifier
}

output "db_endpoint" {
  description = "The connection endpoint"
  value       = aws_db_instance.default.endpoint
}

output "db_address" {
  description = "The DNS name of the database"
  value       = aws_db_instance.default.address
}

output "db_port" {
  description = "The database port"
  value       = aws_db_instance.default.port
}

output "db_resource_id" {
  description = "The database resource identifier"
  value       = aws_db_instance.default.resource_id
}
