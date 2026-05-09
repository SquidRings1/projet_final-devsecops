output "admin_public_ip" {
  value = aws_instance.admin.public_ip
}

output "api_public_ip" {
  value = aws_instance.api.public_ip
}
