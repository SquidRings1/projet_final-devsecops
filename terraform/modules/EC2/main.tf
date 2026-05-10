# TODO: move this after tests
resource "aws_key_pair" "deployer" {
    key_name = "tp-devsecops-terraform"
    public_key = file("~/.ssh/id_ed25519.pub")
}

resource "aws_instance" "admin" {
  ami           = "ami-05d43d5e94bb6eb95" # Amazon Linux 2023 — eu-west-3
  instance_type = "t3.micro"
  key_name      = aws_key_pair.deployer.key_name

  # call SG from main.tf in root with a link to the network module
  subnet_id              = var.public_subnet_ids[0]
  vpc_security_group_ids = [var.ec2_security_group_id]

  root_block_device {
    volume_size = 8
    volume_type = "gp3"
    encrypted   = true
  }

  tags = {
    Name = "${var.environment}-admin"
  }
}


resource "aws_instance" "api" {
  ami           = "ami-05d43d5e94bb6eb95" # Amazon Linux 2023 — eu-west-3
  instance_type = "t3.micro"
  key_name      = aws_key_pair.deployer.key_name

  # call SG from main.tf in root with a link to the network module
  subnet_id              = var.public_subnet_ids[1]
  vpc_security_group_ids = [var.ec2_security_group_id]

  root_block_device {
    volume_size = 8
    volume_type = "gp3"
    encrypted   = true
  }

  tags = {
    Name = "${var.environment}-api"
  }
}

#########################
#      ELASTIC IPs      #
#########################
locals {
  instance_ids = [aws_instance.admin.id, aws_instance.api.id]
}

resource "aws_eip" "static_ips" {
  count  = length(local.instance_ids)
  domain = "vpc"

  tags = {
    Name = "${var.environment}-ec2-eip-${count.index + 1}"
  }
}

resource "aws_eip_association" "eip_assoc" {
  count         = length(local.instance_ids)
  instance_id   = local.instance_ids[count.index]
  allocation_id = aws_eip.static_ips[count.index].id
}