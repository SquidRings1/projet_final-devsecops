##########################
#                        #
#      public -> ECS    #
#      isolated -> RDS   #
#                        #
##########################

data "aws_availability_zones" "available" {
  state = "available"
}

#########################
#         VPC           #
#########################

resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = {
    Name = "${var.environment}-vpc"
  }
}

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.main.id
  tags = {
    Name = "${var.environment}-igw"
  }
}

#########################
#         SUBNETS       #
#########################

# EC2
resource "aws_subnet" "public_subnets" {
  count                   = length(var.ec2_subnets_cidr)
  vpc_id                  = aws_vpc.main.id
  cidr_block              = var.ec2_subnets_cidr[count.index]
  availability_zone       = var.rds_azs[count.index]
  map_public_ip_on_launch = true # maybe use elastic IPs

  tags = {
    Name = "${var.environment}-ec2-subnet-${count.index + 1}"
  }
}

# RDS
resource "aws_subnet" "isolated_subnets" {
  count             = length(var.rds_subnets_cidr)
  vpc_id            = aws_vpc.main.id
  cidr_block        = var.rds_subnets_cidr[count.index]
  availability_zone = var.rds_azs[count.index]

  tags = {
    Name = "${var.environment}-rds-subnet-${count.index + 1}"
  }
}

#########################
#   ROUTE TABLES        #
#########################

# EC2
resource "aws_route_table" "public_rt" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }

  tags = {
    Name = "${var.environment}-public-rt"
  }
}

resource "aws_route_table_association" "public" {
  count          = length(var.ec2_subnets_cidr)
  subnet_id      = aws_subnet.public_subnets[count.index].id
  route_table_id = aws_route_table.public_rt.id
}

# RDS
resource "aws_route_table" "isolated_rt" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${var.environment}-isolated-rt"
  }
}

resource "aws_db_subnet_group" "rds" {
  name       = "${var.environment}-rds-subnet-group"
  subnet_ids = aws_subnet.isolated_subnets[*].id # rds 1 and rds 2

  tags = {
    Name = "${var.environment}-rds-subnet-group"
  }
}

resource "aws_route_table_association" "isolated" {
  count          = length(var.rds_subnets_cidr)
  subnet_id      = aws_subnet.isolated_subnets[count.index].id
  route_table_id = aws_route_table.isolated_rt.id
}

#########################
#  SECURITY GROUPS      #
#########################

# ECS
resource "aws_security_group" "ecs" {
  name        = "${var.environment}-ecs-tasks-sg"
  description = "Security group for ECS tasks"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "${var.environment}-ecs-tasks-sg"
  }
}

# EC2
resource "aws_security_group" "ec2" {
  name        = "${var.environment}-ec2-sg"
  description = "Security group for EC2 instances"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "${var.environment}-ec2-sg"
  }
}

# RDS
resource "aws_security_group" "rds" {
  name        = "${var.environment}-rds-sg"
  description = "Security group for RDS"
  vpc_id      = aws_vpc.main.id


  # ingress {
  #   description = "allow Postgres"
  #   from_port   = var.db_port
  #   to_port     = var.db_port
  #   protocol    = "tcp"
  #   cidr_blocks = [var.vpc_cidr]
  # }

  # egress {
  #   from_port   = 0
  #   to_port     = 0
  #   protocol    = "-1"
  #   cidr_blocks = ["0.0.0.0/0"]
  # }

  tags = {
    Name = "${var.environment}-rds-sg"
  }
}


##############################################################################################
#  INGRESS RULES                                                                             #
# => based on terraform documentation recommendation                                         #
# https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/security_group #
##############################################################################################

# RDS
resource "aws_vpc_security_group_ingress_rule" "rds" {
  description                  = "allow Postgres"
  security_group_id            = aws_security_group.rds.id
  from_port                    = var.db_port
  to_port                      = var.db_port
  ip_protocol                  = "tcp"
  referenced_security_group_id = aws_security_group.ecs.id # permet d'autoriser que les EC2, bloque tout autres choses genre un lambda / goal isolation

  tags = {
    Name = "${var.environment}-rds-postgres-ingress"
  }
}


##############################################################################################
#  EGRESS RULES                                                                             #
# => based on terraform documentation recommendation                                         #
# https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/security_group #
##############################################################################################

# ECS
resource "aws_vpc_security_group_egress_rule" "ecs_all" {
  security_group_id = aws_security_group.ecs.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
  description       = "Allow all outbound" # we don't really need to create restriction because it's out and not in hehe

  tags = {
    Name = "${var.environment}-ecs-egress"
  }
}

# EC2
resource "aws_vpc_security_group_egress_rule" "ec2_all" {
  security_group_id = aws_security_group.ec2.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
  description       = "Allow outbound" # we don't really need to create restriction because it's out and not in hehe

  tags = {
    Name = "${var.environment}-ec2-egress"
  }
}

# RDS
resource "aws_vpc_security_group_egress_rule" "rds_all" {
  security_group_id = aws_security_group.rds.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
  description       = "Allow outbound" # we don't really need to create restriction because it's out and not in hehe

  tags = {
    Name = "${var.environment}-rds-postgres-egress"
  }
}
