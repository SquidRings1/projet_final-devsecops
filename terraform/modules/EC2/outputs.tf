output "admin_public_ip" {
  value = aws_instance.admin.public_ip
}

output "api_public_ip" {
  value = aws_instance.api.public_ip
}

output "ec2_instance_ids" {
  value = [aws_instance.admin.id, aws_instance.api.id]
}

output "launch_template_id" {
  value = aws_launch_template.ec2_template.id
}

output "launch_template_latest_version" {
  value = aws_launch_template.ec2_template.latest_version
}