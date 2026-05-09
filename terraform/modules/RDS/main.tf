resource "aws_db_instance" "default" {
  allocated_storage    = 10
  identifier           = var.db_identifier
  db_name              = var.db_name
  engine               = "postgres"
  engine_version       = "15"
  instance_class       = "db.t3.micro"
  username             = "postgres"
  password             = "foobarbaz" # to be changed, just for test purpose
  parameter_group_name = "default.postgres15"
  skip_final_snapshot  = true

  db_subnet_group_name   = var.db_subnet_group_name
  vpc_security_group_ids = var.security_group_ids
  publicly_accessible    = false
}
