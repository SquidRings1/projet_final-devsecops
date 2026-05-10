output "admin_public_ip" {
  value = aws_instance.admin.public_ip
}

output "api_public_ip" {
  value = aws_instance.api.public_ip
}

output "ec2_instance_ids" {
  value = [aws_instance.admin.id, aws_instance.api.id]
}
