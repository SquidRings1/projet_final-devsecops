###################################################
#  Monitoring host: docker host running             #
#  prometheus + grafana, fed by cadvisor on the     #
#  ECS instances.                                   #
#                                                   #
#  Provisioning files (datasources, dashboards,     #
#  prometheus.yml, docker-compose.yml) are uploaded #
#  to S3 by terraform and pulled by the EC2 at      #
#  boot via the instance role.                      #
###################################################

############
#  SG       #
############

resource "aws_security_group" "monitoring" {
  name        = "${var.environment}-monitoring-sg"
  description = "SG for the prometheus+grafana host"
  vpc_id      = var.vpc_id

  tags = {
    Name = "${var.environment}-monitoring-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "grafana" {
  security_group_id = aws_security_group.monitoring.id
  from_port         = 80
  to_port           = 80
  ip_protocol       = "tcp"
  cidr_ipv4         = "0.0.0.0/0"

  tags = {
    Name = "${var.environment}-grafana"
  }
}

resource "aws_vpc_security_group_ingress_rule" "prometheus" {
  security_group_id = aws_security_group.monitoring.id
  from_port         = 9090
  to_port           = 9090
  ip_protocol       = "tcp"
  cidr_ipv4         = "0.0.0.0/0"

  tags = {
    Name = "${var.environment}-prometheus"
  }
}

# Promtail on each ECS host pushes logs to Loki here.
resource "aws_vpc_security_group_ingress_rule" "loki_from_ecs" {
  security_group_id            = aws_security_group.monitoring.id
  from_port                    = 3100
  to_port                      = 3100
  ip_protocol                  = "tcp"
  referenced_security_group_id = var.ecs_security_group_id

  tags = {
    Name = "${var.environment}-loki-from-ecs"
  }
}

resource "aws_vpc_security_group_egress_rule" "monitoring_all" {
  security_group_id = aws_security_group.monitoring.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

##############################################
#  S3 objects: provisioning assets            #
#  Uploaded into the existing tf state bucket #
#  under the monitoring/ prefix.              #
##############################################

resource "aws_s3_object" "grafana_datasources" {
  bucket = var.s3_bucket_name
  key    = "monitoring/grafana/datasources.yml"
  source = "${path.module}/files/grafana/datasources.yml"
  etag   = filemd5("${path.module}/files/grafana/datasources.yml")
}

resource "aws_s3_object" "grafana_dashboards_provider" {
  bucket = var.s3_bucket_name
  key    = "monitoring/grafana/dashboards.yml"
  source = "${path.module}/files/grafana/dashboards.yml"
  etag   = filemd5("${path.module}/files/grafana/dashboards.yml")
}

resource "aws_s3_object" "grafana_dashboard_cadvisor" {
  bucket = var.s3_bucket_name
  key    = "monitoring/grafana/dashboards/cadvisor.json"
  source = "${path.module}/files/grafana/dashboards/cadvisor.json"
  etag   = filemd5("${path.module}/files/grafana/dashboards/cadvisor.json")
}

resource "aws_s3_object" "grafana_dashboard_security" {
  bucket = var.s3_bucket_name
  key    = "monitoring/grafana/dashboards/security.json"
  source = "${path.module}/files/grafana/dashboards/security.json"
  etag   = filemd5("${path.module}/files/grafana/dashboards/security.json")
}

resource "aws_s3_object" "prometheus_config" {
  bucket = var.s3_bucket_name
  key    = "monitoring/prometheus/prometheus.yml"
  content = templatefile("${path.module}/files/prometheus/prometheus.yml.tftpl", {
    api_host_ip   = var.api_host_private_ip
    admin_host_ip = var.admin_host_private_ip
  })
  etag = md5(templatefile("${path.module}/files/prometheus/prometheus.yml.tftpl", {
    api_host_ip   = var.api_host_private_ip
    admin_host_ip = var.admin_host_private_ip
  }))
}

resource "aws_s3_object" "loki_config" {
  bucket = var.s3_bucket_name
  key    = "monitoring/loki/loki-config.yml"
  source = "${path.module}/files/loki/loki-config.yml"
  etag   = filemd5("${path.module}/files/loki/loki-config.yml")
}

resource "aws_s3_object" "compose" {
  bucket = var.s3_bucket_name
  key    = "monitoring/docker-compose.yml"
  content = templatefile("${path.module}/files/docker-compose.yml.tftpl", {
    grafana_admin_password = var.grafana_admin_password
  })
  etag = md5(templatefile("${path.module}/files/docker-compose.yml.tftpl", {
    grafana_admin_password = var.grafana_admin_password
  }))
}

##############
#  IAM       #
##############

resource "aws_iam_role" "monitoring" {
  name = "${var.environment}-monitoring-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy" "monitoring_s3_read" {
  name = "${var.environment}-monitoring-s3-read"
  role = aws_iam_role.monitoring.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject"]
        Resource = "arn:aws:s3:::${var.s3_bucket_name}/monitoring/*"
      },
      {
        Effect   = "Allow"
        Action   = ["s3:ListBucket"]
        Resource = "arn:aws:s3:::${var.s3_bucket_name}"
        Condition = {
          StringLike = {
            "s3:prefix" = ["monitoring/*", "monitoring"]
          }
        }
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "monitoring_ssm" {
  role       = aws_iam_role.monitoring.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "monitoring" {
  name = "${var.environment}-monitoring-instance-profile"
  role = aws_iam_role.monitoring.name
}

##############
#  EC2       #
##############

locals {
  user_data = <<-EOF
    #!/bin/bash
    set -eux

    # ECS-optimized Amazon Linux 2 has Docker but NOT AWS CLI; install it.
    yum install -y awscli

    systemctl enable --now docker

    # Compose plugin
    mkdir -p /usr/local/lib/docker/cli-plugins
    curl -fsSL https://github.com/docker/compose/releases/download/v2.30.3/docker-compose-linux-x86_64 \
      -o /usr/local/lib/docker/cli-plugins/docker-compose
    chmod +x /usr/local/lib/docker/cli-plugins/docker-compose

    # Pull provisioning assets uploaded by terraform.
    mkdir -p /opt/monitoring
    aws s3 sync s3://${var.s3_bucket_name}/monitoring/ /opt/monitoring/ --region ${var.aws_region}

    cd /opt/monitoring && docker compose up -d
  EOF
}

resource "aws_instance" "monitoring" {
  ami                    = var.ami_id
  instance_type          = "t3.small"
  subnet_id              = var.subnet_id
  private_ip             = var.private_ip
  vpc_security_group_ids = [aws_security_group.monitoring.id]
  iam_instance_profile   = aws_iam_instance_profile.monitoring.name
  user_data              = local.user_data
  # Cloud-init only runs user_data once per instance; an in-place update to
  # the user_data attribute won't re-execute the script. Force replacement
  # when the script changes so the new instance boots through cloud-init fresh.
  user_data_replace_on_change = true

  root_block_device {
    volume_size = 30
    volume_type = "gp3"
    encrypted   = true
  }

  tags = {
    Name = "${var.environment}-monitoring"
  }

  # Make sure all provisioning assets are in S3 before the instance boots.
  depends_on = [
    aws_s3_object.grafana_datasources,
    aws_s3_object.grafana_dashboards_provider,
    aws_s3_object.grafana_dashboard_cadvisor,
    aws_s3_object.grafana_dashboard_security,
    aws_s3_object.prometheus_config,
    aws_s3_object.loki_config,
    aws_s3_object.compose,
  ]
}
