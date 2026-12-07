data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

data "aws_partition" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  region     = data.aws_region.current.region
  partition  = data.aws_partition.current.partition

  image = var.image_digest == null ? "${var.image_repository}:${var.afluem_version}" : "${var.image_repository}:${var.afluem_version}@${var.image_digest}"

  migrate_version = coalesce(var.migrate_version, var.afluem_version)
  migrate_digest  = var.migrate_version == null ? var.image_digest : var.migrate_image_digest
  migrate_image   = local.migrate_digest == null ? "${var.image_repository}:${local.migrate_version}" : "${var.image_repository}:${local.migrate_version}@${local.migrate_digest}"

  public_url = "https://${var.public_hostname}"

  track_hostname = "track.${var.hostname}"

  ports = {
    http       = 8080
    submission = 2587
    track      = 8081
    track_tls  = 8443
    admin      = 9090
  }

  edge_listeners = [
    { port = 443, protocol = "TLS", target_port = local.ports.http },
    { port = 80, protocol = "TCP", target_port = local.ports.http },
    { port = 587, protocol = "TCP", target_port = local.ports.submission },
  ]

  track_listeners = [
    { port = 80, protocol = "TCP", target_port = local.ports.track },
    { port = 443, protocol = "TCP", target_port = local.ports.track_tls },
  ]

  common_environment = merge(
    {
      AFLUEM_HOSTNAME   = var.hostname
      AFLUEM_PUBLIC_URL = local.public_url
      AFLUEM_MIGRATE    = "false"
      AFLUEM_LOG_FORMAT = "json"
    },
    var.acme_email == null ? {} : { AFLUEM_ACME_EMAIL = var.acme_email },
  )

  role_environment = {
    edge = {
      AFLUEM_HTTP_ADDR           = ":${local.ports.http}"
      AFLUEM_SUBMISSION_ADDR     = ":${local.ports.submission}"
      AFLUEM_SUBMISSION_HOSTNAME = var.submission_hostname
      AFLUEM_AWS_PRINCIPAL_ARN   = aws_iam_role.app.arn
    }
    track = {
      AFLUEM_TRACK_ADDR     = ":${local.ports.track}"
      AFLUEM_TRACK_TLS_ADDR = ":${local.ports.track_tls}"
    }
    jobs = {
      AFLUEM_AWS_PRINCIPAL_ARN   = aws_iam_role.app.arn
      AFLUEM_MIGRATE             = "true"
      AFLUEM_SUBMISSION_HOSTNAME = var.submission_hostname
      AFLUEM_TRACK_TLS_ADDR      = ":${local.ports.track_tls}"
    }
    delivery = {}
  }

  environment = { for role, env in local.role_environment : role => merge(local.common_environment, env, var.environment) }

  secrets = merge(var.secret_environment, {
    AFLUEM_DATABASE_URL = module.secrets.database_url_secret_arn
    AFLUEM_SECRET_KEY   = module.secrets.secret_key_secret_arn
  })

  services = var.services

  service_metrics = {
    agent_image    = var.cloudwatch_agent_image
    log_group_name = module.observability.metrics_log_group_name
    namespace      = module.observability.metrics_namespace
    declarations   = module.observability.metric_declarations
  }

  provider_connection_role_arns = coalesce(var.provider_connection_role_arns, ["arn:${local.partition}:iam::*:role/*"])

  container_insights = var.container_insights != "disabled"

  target_groups = merge(
    { for port in distinct([for l in local.edge_listeners : l.target_port]) : "edge-${port}" => {
      load_balancer = module.edge.load_balancer.arn_suffix
      target_group  = module.edge.target_group_arn_suffixes[tostring(port)]
    } },
    { for port in distinct([for l in local.track_listeners : l.target_port]) : "track-${port}" => {
      load_balancer = module.track.load_balancer.arn_suffix
      target_group  = module.track.target_group_arn_suffixes[tostring(port)]
    } },
  )
}

module "secrets" {
  source = "../secrets"

  name            = var.name
  replica_regions = var.secret_replica_regions
}

module "network" {
  source = "../network"

  name                = var.name
  cidr_block          = var.vpc_cidr_block
  az_count            = var.az_count
  nat_gateway_per_az  = var.nat_gateway_per_az
  interface_endpoints = var.interface_endpoints
  kms_key_arn         = module.secrets.kms_key_arn
}

module "observability" {
  source = "../observability"

  name                  = var.name
  kms_key_arn           = module.secrets.kms_key_arn
  log_retention_days    = var.log_retention_days
  alarm_emails          = var.alarm_emails
  database_identifier   = module.database.identifier
  target_groups         = local.target_groups
  delivery_instance_ids = module.delivery.instance_ids
  queue_depth_threshold = var.queue_depth_threshold
  ecs_cluster_name      = aws_ecs_cluster.this.name
  running_task_alarms   = local.container_insights

  queue_oldest_age_threshold_seconds = var.queue_oldest_age_threshold_seconds

  ecs_services = {
    edge  = { service_name = module.edge.service_name, min_capacity = local.services.edge.min_capacity }
    track = { service_name = module.track.service_name, min_capacity = local.services.track.min_capacity }
    jobs  = { service_name = module.jobs.service_name, min_capacity = local.services.jobs.min_capacity }
  }
}

module "database" {
  source = "../database"

  name                   = var.name
  vpc_id                 = module.network.vpc_id
  subnet_ids             = module.network.database_subnet_ids
  kms_key_arn            = module.secrets.kms_key_arn
  database_url_secret_id = module.secrets.database_url_secret_id
  password_version       = var.database.password_version
  instance_class         = var.database.instance_class
  multi_az               = var.database.multi_az
  allocated_storage      = var.database.allocated_storage
  max_allocated_storage  = var.database.max_allocated_storage
  backup_retention_days  = var.database.backup_retention_days
  parameters             = var.database.parameters
  deletion_protection    = var.deletion_protection
  log_retention_days     = var.log_retention_days

  client_security_group_ids = {
    edge     = module.edge.security_group_id
    track    = module.track.security_group_id
    jobs     = module.jobs.security_group_id
    delivery = module.delivery.security_group_id
  }
}

resource "aws_cloudwatch_log_group" "container_insights" {
  #checkov:skip=CKV_AWS_338: Container Insights performance events feed its metrics, which CloudWatch keeps for 15 months; container_insights_log_retention_days sets how long the raw events stay
  count = local.container_insights ? 1 : 0

  name              = "/aws/ecs/containerinsights/${var.name}/performance"
  retention_in_days = var.container_insights_log_retention_days
  kms_key_id        = module.secrets.kms_key_arn
}

resource "aws_ecs_cluster" "this" {
  name = var.name

  setting {
    name  = "containerInsights"
    value = var.container_insights
  }

  depends_on = [aws_cloudwatch_log_group.container_insights]
}

resource "aws_acm_certificate" "public" {
  domain_name       = var.public_hostname
  validation_method = "DNS"

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_route53_record" "certificate_validation" {
  for_each = {
    for o in aws_acm_certificate.public.domain_validation_options : o.domain_name => {
      name   = o.resource_record_name
      type   = o.resource_record_type
      record = o.resource_record_value
    }
  }

  zone_id         = var.zone_id
  name            = each.value.name
  type            = each.value.type
  ttl             = 300
  records         = [each.value.record]
  allow_overwrite = true
}

resource "aws_acm_certificate_validation" "public" {
  certificate_arn         = aws_acm_certificate.public.arn
  validation_record_fqdns = [for r in aws_route53_record.certificate_validation : r.fqdn]
}

data "aws_iam_policy_document" "app_assume" {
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

resource "aws_iam_role" "app" {
  name               = "${var.name}-app"
  description        = "AWS identity of the edge and jobs roles of ${var.name}: AFLUEM_AWS_PRINCIPAL_ARN, which provider connection trust policies name"
  assume_role_policy = data.aws_iam_policy_document.app_assume.json
}

data "aws_iam_policy_document" "provider_connections" {
  statement {
    sid       = "AssumeProviderConnectionRoles"
    actions   = ["sts:AssumeRole"]
    resources = local.provider_connection_role_arns
  }
}

resource "aws_iam_role_policy" "provider_connections" {
  name   = "assume-provider-connection-roles"
  role   = aws_iam_role.app.id
  policy = data.aws_iam_policy_document.provider_connections.json
}

resource "aws_iam_role_policy" "ip_management" {
  name   = "manage-sending-addresses"
  role   = aws_iam_role.app.id
  policy = module.delivery.ip_management_policy_json
}

module "edge" {
  source = "../service"

  name                       = var.name
  role                       = "edge"
  image                      = local.image
  cluster_arn                = aws_ecs_cluster.this.arn
  cluster_name               = aws_ecs_cluster.this.name
  vpc_id                     = module.network.vpc_id
  subnet_ids                 = module.network.private_subnet_ids
  public_subnet_ids          = module.network.public_subnet_ids
  listeners                  = local.edge_listeners
  certificate_arn            = aws_acm_certificate_validation.public.certificate_arn
  access_logs_bucket         = var.access_logs_bucket
  deletion_protection        = var.deletion_protection
  environment                = local.environment.edge
  secrets                    = local.secrets
  kms_key_arn                = module.secrets.kms_key_arn
  task_role_name             = aws_iam_role.app.name
  database_security_group_id = module.database.security_group_id
  egress_tcp_ports           = [443]
  admin_port                 = local.ports.admin
  log_group_name             = module.observability.log_group_names["edge"]
  metrics                    = local.service_metrics
  cpu_architecture           = var.cpu_architecture
  cpu                        = local.services.edge.cpu
  memory                     = local.services.edge.memory
  min_capacity               = local.services.edge.min_capacity
  max_capacity               = local.services.edge.max_capacity
}

module "track" {
  source = "../service"

  name                       = var.name
  role                       = "track"
  image                      = local.image
  cluster_arn                = aws_ecs_cluster.this.arn
  cluster_name               = aws_ecs_cluster.this.name
  vpc_id                     = module.network.vpc_id
  subnet_ids                 = module.network.private_subnet_ids
  public_subnet_ids          = module.network.public_subnet_ids
  listeners                  = local.track_listeners
  access_logs_bucket         = var.access_logs_bucket
  deletion_protection        = var.deletion_protection
  environment                = local.environment.track
  secrets                    = local.secrets
  kms_key_arn                = module.secrets.kms_key_arn
  database_security_group_id = module.database.security_group_id
  egress_tcp_ports           = [443]
  admin_port                 = local.ports.admin
  log_group_name             = module.observability.log_group_names["track"]
  metrics                    = local.service_metrics
  cpu_architecture           = var.cpu_architecture
  cpu                        = local.services.track.cpu
  memory                     = local.services.track.memory
  min_capacity               = local.services.track.min_capacity
  max_capacity               = local.services.track.max_capacity
}

module "jobs" {
  source = "../service"

  name                       = var.name
  role                       = "jobs"
  image                      = local.image
  cluster_arn                = aws_ecs_cluster.this.arn
  cluster_name               = aws_ecs_cluster.this.name
  vpc_id                     = module.network.vpc_id
  subnet_ids                 = module.network.private_subnet_ids
  environment                = local.environment.jobs
  secrets                    = local.secrets
  kms_key_arn                = module.secrets.kms_key_arn
  task_role_name             = aws_iam_role.app.name
  database_security_group_id = module.database.security_group_id
  egress_tcp_ports           = var.jobs_egress_tcp_ports
  admin_port                 = local.ports.admin
  log_group_name             = module.observability.log_group_names["jobs"]
  metrics                    = local.service_metrics
  cpu_architecture           = var.cpu_architecture
  cpu                        = local.services.jobs.cpu
  memory                     = local.services.jobs.memory
  min_capacity               = local.services.jobs.min_capacity
  max_capacity               = local.services.jobs.max_capacity
}

module "delivery" {
  source = "../delivery"

  name                       = var.name
  vpc_id                     = module.network.vpc_id
  database_security_group_id = module.database.security_group_id
  image                      = local.image
  environment                = local.environment.delivery
  secrets                    = local.secrets
  kms_key_arn                = module.secrets.kms_key_arn
  instance_type              = var.delivery_instance_type
  ami_ssm_parameter          = var.delivery_ami_ssm_parameter
  termination_protection     = var.deletion_protection
  admin_port                 = local.ports.admin
  log_group_name             = module.observability.log_group_names["delivery"]

  nodes = { for id, node in var.delivery_nodes : id => {
    subnet_id     = module.network.public_subnet_ids[node.availability_zone_index]
    instance_type = node.instance_type
  } }

  metrics = {
    log_group_name = module.observability.metrics_log_group_name
    namespace      = module.observability.metrics_namespace
    host_namespace = "${module.observability.metrics_namespace}/Host"
    declarations   = module.observability.metric_declarations
  }
}

module "dns" {
  source = "../dns"

  zone_id                  = var.zone_id
  hostname                 = var.hostname
  public_hostname          = var.public_hostname
  submission_hostname      = var.submission_hostname
  track_hostname           = local.track_hostname
  edge_load_balancer       = module.edge.load_balancer
  track_load_balancer      = module.track.load_balancer
  delivery_public_ips      = module.delivery.primary_public_ips
  delivery_allocation_ids  = module.delivery.primary_allocation_ids
  set_delivery_reverse_dns = var.set_delivery_reverse_dns
  spf_ip4                  = var.spf_ip4
  mta_sts_policy_id        = var.mta_sts_policy_id
}

resource "aws_ecs_task_definition" "migrate" {
  family                   = "${var.name}-migrate"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256
  memory                   = 512
  execution_role_arn       = module.jobs.execution_role_arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = var.cpu_architecture
  }

  container_definitions = jsonencode([{
    name                   = "migrate"
    image                  = local.migrate_image
    essential              = true
    readonlyRootFilesystem = true
    command                = ["migrate"]
    environment            = [{ name = "AFLUEM_LOG_FORMAT", value = "json" }]
    secrets                = [{ name = "AFLUEM_DATABASE_URL", valueFrom = module.secrets.database_url_secret_arn }]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = module.observability.log_group_names["jobs"]
        awslogs-region        = local.region
        awslogs-stream-prefix = "migrate"
      }
    }
  }])
}
