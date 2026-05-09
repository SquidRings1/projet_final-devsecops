# TODO: move this after tests
resource "aws_key_pair" "deployer" {
    key_name = "tp-devsecops-terraform"
    public_key = file("~/.ssh/id_ed25519.pub")
}

resource "aws_instance" "admin" {
  ami           = "ami-05d43d5e94bb6eb95" # Amazon Linux 2023 — eu-west-3
  instance_type = "t2.micro"
  key_name      = aws_key_pair.deployer.key_name

  # call SG from main.tf in root with a link to the network module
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
  instance_type = "t2.micro"
  key_name      = aws_key_pair.deployer.key_name

  # call SG from main.tf in root with a link to the network module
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
