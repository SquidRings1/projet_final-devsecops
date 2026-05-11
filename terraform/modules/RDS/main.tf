resource "aws_db_instance" "default" {
  allocated_storage      = 10
  identifier             = var.db_identifier
  db_name                = var.db_name
  engine                 = "mariadb"
  engine_version         = "11.4"
  instance_class         = "db.t3.micro"
  username               = var.db_username
  password               = var.db_password
  parameter_group_name   = "default.mariadb11.4"
  skip_final_snapshot    = true
  db_subnet_group_name   = var.db_subnet_group_name
  vpc_security_group_ids = var.security_group_ids
  publicly_accessible    = false
  storage_encrypted      = true
}
