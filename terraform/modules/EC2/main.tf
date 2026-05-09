resource "aws_instance" "api" {
  ami             = var.ami_id
  instance_type   = "t3.micro"
  subnet_id       = aws_subnet.public_subnets[0].id
  security_groups = [aws_security_group.ecs.id]

  tags = {
    Name = "${var.environment}-api"
  }
}

resource "aws_instance" "admin" {
  ami             = var.ami_id
  instance_type   = "t3.micro"
  subnet_id       = aws_subnet.public_subnets[1].id
  security_groups = [aws_security_group.ecs.id]

  tags = {
    Name = "${var.environment}-admin"
  }
}