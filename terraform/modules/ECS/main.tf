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

# ECS Configuration
mkdir -p /ecs/service-storage
chmod 755 /ecs/service-storage

echo "ECS_CLUSTER=${aws_ecs_cluster.main.name}" >> /etc/ecs/ecs.config
echo "ECS_ENABLE_CONTAINER_METADATA=true" >> /etc/ecs/ecs.config
systemctl enable --now amazon-ecs-agent

# Monitoring Stack Setup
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

data "aws_ssm_parameter" "ecs_node_ami" {
  name = "/aws/service/ecs/optimized-ami/amazon-linux-2/recommended/image_id"
}

resource "aws_ecs_cluster" "main" {
  name = "gocyc-${var.environment}-ecs-cluster"
}

resource "aws_ecs_task_definition" "service_api" {
  family                   = "${var.environment}-service-api"
  network_mode             = "bridge"
  requires_compatibilities = ["EC2"]
  execution_role_arn       = var.ecs_task_execution_role_arn
  container_definitions = jsonencode([
    {
      name      = "api"
      image     = "${var.ecr_registry_url_api}:latest"
      cpu       = 128
      memory    = 1024
      essential = true
      portMappings = [
        {
          containerPort = 8080
          hostPort      = 80
          protocol      = "tcp"
        }
      ]
      environment = [
        { name = "APP_ENV", value = var.environment },
        { name = "LOG_CHANNEL", value = "stderr" },
        { name = "DB_CONNECTION", value = "mysql" },
        { name = "DB_HOST", value = var.db_host },
        { name = "DB_PORT", value = tostring(var.db_port) },
        { name = "DB_DATABASE", value = var.db_name },
        { name = "DB_USERNAME", value = var.db_username },
        { name = "DB_OWNER", value = "false" },
      ]
      secrets = [
        { name = "DB_PASSWORD", valueFrom = var.db_password_ssm_arn },
        { name = "APP_KEY", valueFrom = var.app_key_api_ssm_arn },
      ]
    }
  ])

  volume {
    name      = "service-storage"
    host_path = "/ecs/service-storage"
  }

  placement_constraints {
    type       = "memberOf"
    expression = "attribute:ecs.availability-zone in [eu-west-3a, eu-west-3b]"
  }
}

resource "aws_ecs_task_definition" "service_admin" {
  family                   = "${var.environment}-service-admin"
  network_mode             = "bridge"
  requires_compatibilities = ["EC2"]
  execution_role_arn       = var.ecs_task_execution_role_arn
  container_definitions = jsonencode([
    {
      name      = "admin"
      image     = "${var.ecr_registry_url_admin}:latest"
      cpu       = 128
      memory    = 256
      essential = true
      portMappings = [
        {
          containerPort = 8080
          hostPort      = 80
          protocol      = "tcp"
        }
      ]
      environment = [
        { name = "APP_ENV", value = var.environment },
        { name = "LOG_CHANNEL", value = "stderr" },
        { name = "DB_CONNECTION", value = "mysql" },
        { name = "DB_HOST", value = var.db_host },
        { name = "DB_PORT", value = tostring(var.db_port) },
        { name = "DB_DATABASE", value = var.db_name },
        { name = "DB_USERNAME", value = var.db_username },
        { name = "DB_OWNER", value = "true" },
        { name = "RUN_SEEDERS", value = "true" },
      ]
      secrets = [
        { name = "DB_PASSWORD", valueFrom = var.db_password_ssm_arn },
        { name = "APP_KEY", valueFrom = var.app_key_admin_ssm_arn },
      ]
    }
  ])

  volume {
    name      = "service-storage"
    host_path = "/ecs/service-storage"
  }

  placement_constraints {
    type       = "memberOf"
    expression = "attribute:ecs.availability-zone in [eu-west-3a, eu-west-3b]"
  }
}

resource "aws_launch_template" "ecs_asg_api" {
  name_prefix   = "ecs-asg-"
  image_id      = data.aws_ssm_parameter.ecs_node_ami.value
  instance_type = "t3.small"

  vpc_security_group_ids = [var.ecs_security_group_id]

  iam_instance_profile {
    arn = var.ecs_instance_profile_arn
  }

  block_device_mappings {
    device_name = "/dev/xvda"
    ebs {
      volume_size           = 30
      volume_type           = "gp3"
      encrypted             = true
      delete_on_termination = true
    }
  }


  user_data = base64encode(<<-EOF
#!/bin/bash
mkdir -p /ecs/service-storage
chmod 755 /ecs/service-storage

echo "ECS_CLUSTER=${aws_ecs_cluster.main.name}" >> /etc/ecs/ecs.config
echo "ECS_ENABLE_CONTAINER_METADATA=true" >> /etc/ecs/ecs.config
systemctl enable --now amazon-ecs-agent
EOF
  )
}

resource "aws_launch_template" "ecs_asg_admin" {
  name_prefix   = "ecs-asg-"
  image_id      = data.aws_ssm_parameter.ecs_node_ami.value
  instance_type = "t3.small"

  vpc_security_group_ids = [var.ecs_security_group_id]

  iam_instance_profile {
    arn = var.ecs_instance_profile_arn
  }

  block_device_mappings {
    device_name = "/dev/xvda"
    ebs {
      volume_size           = 30
      volume_type           = "gp3"
      encrypted             = true
      delete_on_termination = true
    }
  }


  user_data = base64encode(<<-EOF
#!/bin/bash
mkdir -p /ecs/service-storage
chmod 755 /ecs/service-storage

echo "ECS_CLUSTER=${aws_ecs_cluster.main.name}" >> /etc/ecs/ecs.config
echo "ECS_ENABLE_CONTAINER_METADATA=true" >> /etc/ecs/ecs.config
systemctl enable --now amazon-ecs-agent

# Start cAdvisor
systemctl enable --now docker
docker run -d --name cadvisor --privileged --restart=always \
  -v /:/rootfs:ro -v /var/run:/var/run:ro -v /sys:/sys:ro \
  -v /var/lib/docker/:/var/lib/docker:ro \
  -p 8083:8080 \
  gcr.io/cadvisor/cadvisor:v0.55.1
EOF
  )
}

resource "aws_autoscaling_group" "ecs_asg_api" {
  name                = "${var.environment}-ecs-asg-api"
  desired_capacity    = 1
  max_size            = 1
  min_size            = 1
  vpc_zone_identifier = var.public_subnet_ids

  launch_template {
    id      = aws_launch_template.ecs_asg_api.id
    version = "$Latest"
  }

  tag {
    key                 = "AmazonECSManaged"
    value               = "true"
    propagate_at_launch = true
  }
}

resource "aws_autoscaling_group" "ecs_asg_admin" {
  name                = "${var.environment}-ecs-asg-admin"
  desired_capacity    = 1
  max_size            = 1
  min_size            = 1
  vpc_zone_identifier = var.public_subnet_ids

  launch_template {
    id      = aws_launch_template.ecs_asg_admin.id
    version = "$Latest"
  }

  tag {
    key                 = "AmazonECSManaged"
    value               = "true"
    propagate_at_launch = true
  }
}

resource "aws_ecs_capacity_provider" "ec2_api" {
  name = "${var.environment}-ecs-ec2-api-cp"

  auto_scaling_group_provider {
    auto_scaling_group_arn         = aws_autoscaling_group.ecs_asg_api.arn
    managed_termination_protection = "DISABLED"

    managed_scaling {
      status                    = "ENABLED"
      target_capacity           = 100
      minimum_scaling_step_size = 1
      maximum_scaling_step_size = 2
    }
  }
}

resource "aws_ecs_capacity_provider" "ec2_admin" {
  name = "${var.environment}-ecs-ec2-admin-cp"

  auto_scaling_group_provider {
    auto_scaling_group_arn         = aws_autoscaling_group.ecs_asg_admin.arn
    managed_termination_protection = "DISABLED"

    managed_scaling {
      status                    = "ENABLED"
      target_capacity           = 100
      minimum_scaling_step_size = 1
      maximum_scaling_step_size = 2
    }
  }
}

resource "aws_ecs_cluster_capacity_providers" "ec2" {
  cluster_name = aws_ecs_cluster.main.name

  capacity_providers = [aws_ecs_capacity_provider.ec2_api.name, aws_ecs_capacity_provider.ec2_admin.name]

  # default_capacity_provider_strategy {
  #   capacity_provider = aws_ecs_capacity_provider.ec2.name
  #   weight            = 1
  # }
}

resource "aws_ecs_service" "ec2_api" {
  name                 = "${var.environment}-service-api"
  cluster              = aws_ecs_cluster.main.id
  task_definition      = aws_ecs_task_definition.service_api.arn
  desired_count        = 1
  force_new_deployment = true
  # One-at-a-time deploys: stop old task before starting new.
  # Required because bridge-mode tasks have static hostPort, so two
  # revisions can't run on the same host simultaneously.
  deployment_minimum_healthy_percent = 0
  deployment_maximum_percent         = 100
  availability_zone_rebalancing      = "DISABLED"

  capacity_provider_strategy {
    capacity_provider = aws_ecs_capacity_provider.ec2_api.name
    weight            = 1
  }

  ordered_placement_strategy {
    type  = "spread"
    field = "attribute:ecs.availability-zone"
  }

  depends_on = [aws_ecs_cluster_capacity_providers.ec2]
}

resource "aws_ecs_service" "ec2_admin" {
  name                               = "${var.environment}-service-admin"
  cluster                            = aws_ecs_cluster.main.id
  task_definition                    = aws_ecs_task_definition.service_admin.arn
  desired_count                      = 1
  force_new_deployment               = true
  deployment_minimum_healthy_percent = 0
  deployment_maximum_percent         = 100
  availability_zone_rebalancing      = "DISABLED"

  capacity_provider_strategy {
    capacity_provider = aws_ecs_capacity_provider.ec2_admin.name
    weight            = 1
  }

  ordered_placement_strategy {
    type  = "spread"
    field = "attribute:ecs.availability-zone"
  }

  depends_on = [aws_ecs_cluster_capacity_providers.ec2]
}

