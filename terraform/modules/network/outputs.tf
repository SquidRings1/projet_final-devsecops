output "vpc_id" {
  value = aws_vpc.main.id
}

output "public_subnet_ids" {
  value = aws_subnet.public_subnets[*].id
}

output "private_subnet_ids" {
  value = aws_subnet.private_subnets[*].id
}

# RDS don't need output here because he already consume him in aws_db_subnet_group so RDS module just recive group name

output "rds_subnet_group_name" {
  value = aws_db_subnet_group.rds.name
}

output "rds_security_group_id" {
  value = aws_security_group.rds.id
}

output "ec2_security_group_id" {
  value = aws_security_group.ec2.id
}

output "ecs_security_group_id" {
  value = aws_security_group.ecs.id
}
