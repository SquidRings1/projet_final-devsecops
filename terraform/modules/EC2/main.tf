# TODO: move this after tests
resource "aws_key_pair" "deployer" {
    key_name = "tp-devsecops-terraform"
    public_key = file("~/.ssh/id_ed25519.pub")
}

resource "aws_launch_template" "ec2_template" {
  name_prefix            = "ec2-"
  image_id               = "ami-05d43d5e94bb6eb95"
  instance_type          = "t3.micro"
  vpc_security_group_ids = [var.ec2_security_group_id]
  key_name      = aws_key_pair.deployer.key_name

  block_device_mappings {
    device_name = "/dev/xvda"
    ebs {
      volume_size           = 30
      volume_type           = "gp3"
      encrypted             = true
      delete_on_termination = true
    }
  }
}

resource "aws_instance" "admin" {
  launch_template {
    id      = aws_launch_template.ec2_template.id
    version = "$Latest"
  }

  subnet_id = var.public_subnet_ids[0]

  tags = {
    Name = "${var.environment}-admin"
  }
}

resource "aws_instance" "api" {
  launch_template {
    id      = aws_launch_template.ec2_template.id
    version = "$Latest"
  }

  subnet_id = var.public_subnet_ids[1]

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