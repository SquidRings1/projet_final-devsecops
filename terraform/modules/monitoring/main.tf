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
  from_port         = 3000
  to_port           = 3000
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

resource "aws_vpc_security_group_egress_rule" "monitoring_all" {
  security_group_id = aws_security_group.monitoring.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

# Inlined compose + prometheus.yml are baked into user_data. Edits here
# require a terraform apply (instance gets replaced).
locals {
  prometheus_yml = <<-YAML
    global:
      scrape_interval: 15s

    scrape_configs:
      - job_name: 'prometheus'
        static_configs:
          - targets: ['localhost:9090']

      - job_name: 'cadvisor'
        static_configs:
          - targets:
              - '${var.api_host_private_ip}:8083'
              - '${var.admin_host_private_ip}:8083'
  YAML

  compose_yml = <<-YAML
    name: monitoring

    services:
      prometheus:
        image: prom/prometheus:v3.11.3
        restart: unless-stopped
        volumes:
          - /opt/monitoring/prometheus.yml:/etc/prometheus/prometheus.yml:ro
          - prometheus_data:/prometheus
        ports:
          - "9090:9090"

      grafana:
        image: grafana/grafana:13.0.1
        restart: unless-stopped
        environment:
          - GF_SECURITY_ADMIN_PASSWORD=${var.grafana_admin_password}
        volumes:
          - grafana_data:/var/lib/grafana
        ports:
          - "3000:3000"

    volumes:
      prometheus_data:
      grafana_data:
  YAML

  user_data = <<-EOF
    #!/bin/bash
    set -eux
    dnf update -y || yum update -y
    dnf install -y docker || yum install -y docker
    systemctl enable --now docker

    # docker compose plugin (Amazon Linux 2023 + AL2 fallback)
    mkdir -p /usr/local/lib/docker/cli-plugins
    curl -fsSL https://github.com/docker/compose/releases/download/v2.30.3/docker-compose-linux-x86_64 \
      -o /usr/local/lib/docker/cli-plugins/docker-compose
    chmod +x /usr/local/lib/docker/cli-plugins/docker-compose

    mkdir -p /opt/monitoring
    cat > /opt/monitoring/prometheus.yml <<'PROM'
    ${local.prometheus_yml}
    PROM
    cat > /opt/monitoring/docker-compose.yml <<'COMPOSE'
    ${local.compose_yml}
    COMPOSE

    cd /opt/monitoring && docker compose up -d
  EOF
}

resource "aws_instance" "monitoring" {
  ami                    = var.ami_id
  instance_type          = "t3.small"
  subnet_id              = var.subnet_id
  vpc_security_group_ids = [aws_security_group.monitoring.id]
  user_data              = local.user_data

  root_block_device {
    volume_size = 20
    volume_type = "gp3"
    encrypted   = true
  }

  tags = {
    Name = "${var.environment}-monitoring"
  }
}
