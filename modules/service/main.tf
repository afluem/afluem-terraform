data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

data "aws_partition" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  region     = data.aws_region.current.region
  partition  = data.aws_partition.current.partition

  full_name = "${var.name}-${var.role}"

  target_ports = toset([for l in var.listeners : tostring(l.target_port)])
  has_nlb      = length(var.listeners) > 0

  environment = merge(var.environment, {
    AFLUEM_MODES      = var.role
    AFLUEM_ADMIN_ADDR = ":${var.admin_port}"
  })

  prometheus_config = yamlencode({
    global = {
      scrape_interval = "60s"
      scrape_timeout  = "10s"
    }
    scrape_configs = [{
      job_name = "afluem"
      static_configs = [{
        targets = ["127.0.0.1:${var.admin_port}"]
        labels = {
          deployment = var.name
          role       = var.role
        }
      }]
    }]
  })

  agent_config = jsonencode({
    agent = {
      region = local.region
    }
    logs = {
      metrics_collected = {
        prometheus = {
          log_group_name         = var.metrics.log_group_name
          prometheus_config_path = "env:PROMETHEUS_CONFIG_CONTENT"
          emf_processor = {
            metric_namespace   = var.metrics.namespace
            metric_declaration = var.metrics.declarations
          }
        }
      }
    }
  })

  app_container = {
    name                   = "afluem"
    image                  = var.image
    essential              = true
    readonlyRootFilesystem = true
    stopTimeout            = var.stop_timeout_seconds
    portMappings = [for p in concat([for tp in local.target_ports : tonumber(tp)], [var.admin_port]) : {
      containerPort = p
      protocol      = "tcp"
    }]
    environment = [for k in sort(keys(local.environment)) : { name = k, value = local.environment[k] }]
    secrets     = [for k in sort(keys(var.secrets)) : { name = k, valueFrom = var.secrets[k] }]
    ulimits = [{
      name      = "nofile"
      softLimit = 65536
      hardLimit = 65536
    }]
    healthCheck = {
      command     = ["CMD", "/usr/local/bin/afluem", "health"]
      interval    = 15
      timeout     = 5
      retries     = 3
      startPeriod = 60
    }
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = var.log_group_name
        awslogs-region        = local.region
        awslogs-stream-prefix = var.role
      }
    }
  }

  agent_container = {
    name                   = "cloudwatch-agent"
    image                  = var.metrics.agent_image
    essential              = false
    readonlyRootFilesystem = false
    environment = [
      { name = "CW_CONFIG_CONTENT", value = local.agent_config },
      { name = "PROMETHEUS_CONFIG_CONTENT", value = local.prometheus_config },
    ]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = var.log_group_name
        awslogs-region        = local.region
        awslogs-stream-prefix = "cloudwatch-agent"
      }
    }
  }
}

data "aws_iam_policy_document" "tasks_assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }

    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = ["arn:${local.partition}:ecs:${local.region}:${local.account_id}:*"]
    }
  }
}

resource "aws_iam_role" "execution" {
  name               = "${local.full_name}-execution"
  assume_role_policy = data.aws_iam_policy_document.tasks_assume.json
}

data "aws_iam_policy_document" "execution" {
  statement {
    sid       = "WriteContainerLogs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:${var.log_group_name}:*"]
  }

  dynamic "statement" {
    for_each = length(var.secrets) > 0 ? [1] : []

    content {
      sid       = "ReadInjectedSecrets"
      actions   = ["secretsmanager:GetSecretValue"]
      resources = distinct(values(var.secrets))
    }
  }

  statement {
    sid       = "DecryptWithTheDeploymentKey"
    actions   = ["kms:Decrypt"]
    resources = [var.kms_key_arn]
  }
}

resource "aws_iam_role_policy" "execution" {
  name   = "start-tasks"
  role   = aws_iam_role.execution.id
  policy = data.aws_iam_policy_document.execution.json
}

resource "aws_iam_role" "task" {
  count = var.task_role_name == null ? 1 : 0

  name               = "${local.full_name}-task"
  assume_role_policy = data.aws_iam_policy_document.tasks_assume.json
}

locals {
  task_role_name = var.task_role_name == null ? aws_iam_role.task[0].name : var.task_role_name
}

data "aws_iam_role" "task" {
  name = local.task_role_name
}

data "aws_iam_policy_document" "metrics" {
  statement {
    sid = "PublishPrometheusMetricsAsEmbeddedMetricFormat"
    actions = [
      "logs:CreateLogStream",
      "logs:DescribeLogStreams",
      "logs:PutLogEvents",
    ]
    resources = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:${var.metrics.log_group_name}:*"]
  }
}

resource "aws_iam_role_policy" "metrics" {
  name   = "${var.role}-publish-metrics"
  role   = local.task_role_name
  policy = data.aws_iam_policy_document.metrics.json
}

resource "aws_ecs_task_definition" "this" {
  family                   = local.full_name
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = var.cpu
  memory                   = var.memory
  execution_role_arn       = aws_iam_role.execution.arn
  task_role_arn            = data.aws_iam_role.task.arn
  container_definitions    = jsonencode([local.app_container, local.agent_container])

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = var.cpu_architecture
  }
}

resource "aws_security_group" "task" {
  name        = "${local.full_name}-task"
  description = "Tasks of the ${var.role} role of ${var.name}"
  vpc_id      = var.vpc_id

  tags = {
    Name = "${local.full_name}-task"
  }
}

resource "aws_vpc_security_group_egress_rule" "task_tcp" {
  for_each = toset([for p in var.egress_tcp_ports : tostring(p)])

  security_group_id = aws_security_group.task.id
  description       = "Outbound TCP ${each.key}"
  ip_protocol       = "tcp"
  from_port         = tonumber(each.key)
  to_port           = tonumber(each.key)
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "task_database" {
  security_group_id            = aws_security_group.task.id
  description                  = "PostgreSQL"
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  referenced_security_group_id = var.database_security_group_id
}

resource "aws_security_group" "nlb" {
  count = local.has_nlb ? 1 : 0

  name        = "${local.full_name}-nlb"
  description = "Network Load Balancer of the ${var.role} role of ${var.name}"
  vpc_id      = var.vpc_id

  tags = {
    Name = "${local.full_name}-nlb"
  }
}

resource "aws_vpc_security_group_ingress_rule" "nlb_listener" {
  for_each = local.has_nlb ? { for l in var.listeners : tostring(l.port) => l } : {}

  security_group_id = aws_security_group.nlb[0].id
  description       = "Public ${each.value.protocol} ${each.key}"
  ip_protocol       = "tcp"
  from_port         = each.value.port
  to_port           = each.value.port
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "nlb_to_task" {
  for_each = local.has_nlb ? setunion(local.target_ports, [tostring(var.admin_port)]) : toset([])

  security_group_id            = aws_security_group.nlb[0].id
  description                  = "Tasks on ${each.key}"
  ip_protocol                  = "tcp"
  from_port                    = tonumber(each.key)
  to_port                      = tonumber(each.key)
  referenced_security_group_id = aws_security_group.task.id
}

resource "aws_vpc_security_group_ingress_rule" "task_from_nlb" {
  for_each = local.has_nlb ? setunion(local.target_ports, [tostring(var.admin_port)]) : toset([])

  security_group_id            = aws_security_group.task.id
  description                  = "Load balancer on ${each.key}"
  ip_protocol                  = "tcp"
  from_port                    = tonumber(each.key)
  to_port                      = tonumber(each.key)
  referenced_security_group_id = aws_security_group.nlb[0].id
}

resource "aws_lb" "this" {
  #checkov:skip=CKV_AWS_91: access logs are opt-in through var.access_logs_bucket
  count = local.has_nlb ? 1 : 0

  name                             = local.full_name
  load_balancer_type               = "network"
  internal                         = false
  subnets                          = var.public_subnet_ids
  security_groups                  = [aws_security_group.nlb[0].id]
  enable_cross_zone_load_balancing = true
  enable_deletion_protection       = var.deletion_protection

  dynamic "access_logs" {
    for_each = var.access_logs_bucket == null ? [] : [var.access_logs_bucket]

    content {
      bucket  = access_logs.value
      prefix  = local.full_name
      enabled = true
    }
  }
}

resource "aws_lb_target_group" "this" {
  for_each = local.has_nlb ? local.target_ports : toset([])

  name                   = "${local.full_name}-${each.key}"
  port                   = tonumber(each.key)
  protocol               = "TCP"
  target_type            = "ip"
  vpc_id                 = var.vpc_id
  preserve_client_ip     = "true"
  deregistration_delay   = 30
  connection_termination = true

  health_check {
    protocol            = "HTTP"
    port                = tostring(var.admin_port)
    path                = "/readyz"
    matcher             = "200"
    interval            = 10
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }
}

resource "aws_lb_listener" "this" {
  #checkov:skip=CKV_AWS_2: Network Load Balancer listeners carry SMTP, ACME HTTP-01 and TLS passthrough, which are not HTTP
  #checkov:skip=CKV_AWS_103: TLS listeners use var.ssl_policy (TLS 1.2 or 1.3); TCP listeners carry STARTTLS or TLS that Afluem ends itself
  for_each = local.has_nlb ? { for l in var.listeners : tostring(l.port) => l } : {}

  load_balancer_arn = aws_lb.this[0].arn
  port              = each.value.port
  protocol          = each.value.protocol
  certificate_arn   = each.value.protocol == "TLS" ? var.certificate_arn : null
  ssl_policy        = each.value.protocol == "TLS" ? var.ssl_policy : null

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.this[tostring(each.value.target_port)].arn
  }
}

resource "aws_ecs_service" "this" {
  name                               = local.full_name
  cluster                            = var.cluster_arn
  task_definition                    = aws_ecs_task_definition.this.arn
  launch_type                        = "FARGATE"
  platform_version                   = "LATEST"
  desired_count                      = var.min_capacity
  deployment_minimum_healthy_percent = 100
  deployment_maximum_percent         = 200
  health_check_grace_period_seconds  = local.has_nlb ? 60 : null
  propagate_tags                     = "SERVICE"
  enable_ecs_managed_tags            = true
  availability_zone_rebalancing      = "ENABLED"
  wait_for_steady_state              = false

  network_configuration {
    subnets          = var.subnet_ids
    security_groups  = [aws_security_group.task.id]
    assign_public_ip = false
  }

  dynamic "load_balancer" {
    for_each = aws_lb_target_group.this

    content {
      target_group_arn = load_balancer.value.arn
      container_name   = "afluem"
      container_port   = tonumber(load_balancer.key)
    }
  }

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  lifecycle {
    ignore_changes = [desired_count]
  }

  depends_on = [aws_lb_listener.this]
}

resource "aws_appautoscaling_target" "this" {
  service_namespace  = "ecs"
  scalable_dimension = "ecs:service:DesiredCount"
  resource_id        = "service/${var.cluster_name}/${aws_ecs_service.this.name}"
  min_capacity       = var.min_capacity
  max_capacity       = var.max_capacity
}

resource "aws_appautoscaling_policy" "cpu" {
  name               = "${local.full_name}-cpu"
  policy_type        = "TargetTrackingScaling"
  service_namespace  = aws_appautoscaling_target.this.service_namespace
  scalable_dimension = aws_appautoscaling_target.this.scalable_dimension
  resource_id        = aws_appautoscaling_target.this.resource_id

  target_tracking_scaling_policy_configuration {
    target_value       = var.cpu_target_percent
    scale_in_cooldown  = 300
    scale_out_cooldown = 60

    predefined_metric_specification {
      predefined_metric_type = "ECSServiceAverageCPUUtilization"
    }
  }
}
