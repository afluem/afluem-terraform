data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

data "aws_partition" "current" {}

data "aws_ssm_parameter" "ami" {
  name = var.ami_ssm_parameter
}

locals {
  account_id = data.aws_caller_identity.current.account_id
  region     = data.aws_region.current.region
  partition  = data.aws_partition.current.partition

  parameter_prefix = "/afluem/${var.name}/delivery"

  environment = merge(var.environment, {
    AFLUEM_MODES      = "delivery"
    AFLUEM_ADMIN_ADDR = "127.0.0.1:${var.admin_port}"
  })

  env_file = join("\n", [for k in sort(keys(local.environment)) : "${k}=${local.environment[k]}"])

  secrets_file = join("\n", [for k in sort(keys(var.secrets)) : "${k}=${var.secrets[k]}"])

  unit = templatefile("${path.module}/templates/afluem.service.tftpl", {
    log_group_name       = var.log_group_name
    stop_timeout_seconds = var.stop_timeout_seconds
  })

  inbound_ports = {
    smtp  = 25
    http  = 80
    https = 443
  }

  egress_ports = {
    smtp  = 25
    http  = 80
    https = 443
  }

  prometheus_config = { for node in keys(var.nodes) : node => yamlencode({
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
          role       = "delivery"
          node       = node
        }
      }]
    }]
  }) }

  agent_config = jsonencode({
    agent = {
      region = local.region
    }
    metrics = {
      namespace = var.metrics.host_namespace
      append_dimensions = {
        InstanceId = "$${aws:InstanceId}"
      }
      metrics_collected = {
        mem = {
          measurement = ["mem_used_percent"]
        }
        disk = {
          measurement = ["used_percent"]
          resources   = ["/"]
        }
      }
    }
    logs = {
      metrics_collected = {
        prometheus = {
          log_group_name         = var.metrics.log_group_name
          prometheus_config_path = "/opt/aws/amazon-cloudwatch-agent/etc/prometheus.yaml"
          emf_processor = {
            metric_namespace   = var.metrics.namespace
            metric_declaration = var.metrics.declarations
          }
        }
      }
    }
  })
}

resource "aws_ssm_parameter" "image" {
  name        = "${local.parameter_prefix}/image"
  description = "Container image the delivery nodes of ${var.name} run; a node reads it when afluem.service starts."
  type        = "SecureString"
  key_id      = var.kms_key_arn
  value       = var.image
}

resource "aws_ssm_parameter" "environment" {
  name        = "${local.parameter_prefix}/environment"
  description = "Plain environment of the delivery nodes of ${var.name}, one NAME=value per line."
  type        = "SecureString"
  key_id      = var.kms_key_arn
  value       = local.env_file
}

resource "aws_ssm_parameter" "secrets" {
  name        = "${local.parameter_prefix}/secrets"
  description = "Secret environment of the delivery nodes of ${var.name}, one NAME=<Secrets Manager ARN> per line; afluem-sync reads each secret when afluem.service starts."
  type        = "SecureString"
  key_id      = var.kms_key_arn
  value       = local.secrets_file
}

resource "aws_ssm_parameter" "unit" {
  name        = "${local.parameter_prefix}/unit"
  description = "systemd unit afluem.service of the delivery nodes of ${var.name}; afluem-sync installs it, and afluem-sync --reload loads it."
  type        = "SecureString"
  key_id      = var.kms_key_arn
  value       = local.unit
}

resource "aws_ssm_parameter" "cloudwatch_agent" {
  name        = "${local.parameter_prefix}/cloudwatch-agent"
  description = "CloudWatch agent configuration of the delivery nodes of ${var.name}; afluem-sync restarts the agent when it changes."
  type        = "SecureString"
  key_id      = var.kms_key_arn
  value       = local.agent_config
}

resource "aws_ssm_parameter" "prometheus" {
  for_each = var.nodes

  name        = "${local.parameter_prefix}/nodes/${each.key}/prometheus"
  description = "Prometheus scrape configuration of the CloudWatch agent on delivery node ${each.key} of ${var.name}."
  type        = "SecureString"
  key_id      = var.kms_key_arn
  value       = local.prometheus_config[each.key]
}

resource "aws_security_group" "this" {
  name        = "${var.name}-delivery"
  description = "Delivery nodes of ${var.name}: SMTP, ACME and MTA-STS in; SMTP and HTTPS out"
  vpc_id      = var.vpc_id

  tags = {
    Name = "${var.name}-delivery"
  }
}

resource "aws_vpc_security_group_ingress_rule" "public" {
  #checkov:skip=CKV_AWS_260: port 80 answers ACME HTTP-01 for AFLUEM_HOSTNAME, which the CA reaches from the internet
  for_each = local.inbound_ports

  security_group_id = aws_security_group.this.id
  description       = "Public ${each.key}"
  ip_protocol       = "tcp"
  from_port         = each.value
  to_port           = each.value
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "internet" {
  for_each = local.egress_ports

  security_group_id = aws_security_group.this.id
  description       = "Outbound ${each.key}"
  ip_protocol       = "tcp"
  from_port         = each.value
  to_port           = each.value
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "database" {
  security_group_id            = aws_security_group.this.id
  description                  = "PostgreSQL"
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  referenced_security_group_id = var.database_security_group_id
}

data "aws_iam_policy_document" "assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "this" {
  name               = "${var.name}-delivery"
  assume_role_policy = data.aws_iam_policy_document.assume.json
}

resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.this.name
  policy_arn = "arn:${local.partition}:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

data "aws_iam_policy_document" "node" {
  statement {
    sid     = "ReadNodeParameters"
    actions = ["ssm:GetParameter"]
    resources = concat(
      [
        aws_ssm_parameter.image.arn,
        aws_ssm_parameter.environment.arn,
        aws_ssm_parameter.secrets.arn,
        aws_ssm_parameter.unit.arn,
        aws_ssm_parameter.cloudwatch_agent.arn,
      ],
      [for p in aws_ssm_parameter.prometheus : p.arn],
    )
  }

  statement {
    sid       = "ReadSecrets"
    actions   = ["secretsmanager:GetSecretValue"]
    resources = distinct(values(var.secrets))
  }

  statement {
    sid       = "DecryptWithTheDeploymentKey"
    actions   = ["kms:Decrypt"]
    resources = [var.kms_key_arn]
  }

  statement {
    sid = "WriteLogsAndEmbeddedMetrics"
    actions = [
      "logs:CreateLogStream",
      "logs:DescribeLogStreams",
      "logs:PutLogEvents",
    ]
    resources = [
      "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:${var.log_group_name}:*",
      "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:${var.metrics.log_group_name}:*",
    ]
  }

  statement {
    sid       = "PublishHostMetrics"
    actions   = ["cloudwatch:PutMetricData"]
    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "cloudwatch:namespace"
      values   = [var.metrics.host_namespace]
    }
  }
}

resource "aws_iam_role_policy" "node" {
  name   = "run-delivery-node"
  role   = aws_iam_role.this.id
  policy = data.aws_iam_policy_document.node.json
}

resource "aws_iam_instance_profile" "this" {
  name = "${var.name}-delivery"
  role = aws_iam_role.this.name
}

resource "aws_network_interface" "this" {
  for_each = var.nodes

  subnet_id         = each.value.subnet_id
  security_groups   = [aws_security_group.this.id]
  description       = "Afluem ${var.name} delivery node ${each.key}; Afluem manages its secondary private IPs"
  source_dest_check = true

  tags = {
    Name        = "${var.name}-delivery-${each.key}"
    afluem-node = each.key
  }

  lifecycle {
    ignore_changes = [private_ips, private_ips_count, private_ip_list, private_ip_list_enabled]
  }
}

resource "aws_eip" "primary" {
  #checkov:skip=CKV2_AWS_19: the address is associated with the node network interface, which is the primary interface of its instance
  for_each = var.nodes

  domain                    = "vpc"
  network_interface         = aws_network_interface.this[each.key].id
  associate_with_private_ip = aws_network_interface.this[each.key].private_ip

  tags = {
    Name        = "${var.name}-delivery-${each.key}"
    afluem-node = each.key
  }
}

resource "aws_instance" "this" {
  for_each = var.nodes

  ami                     = data.aws_ssm_parameter.ami.insecure_value
  instance_type           = coalesce(each.value.instance_type, var.instance_type)
  iam_instance_profile    = aws_iam_instance_profile.this.name
  ebs_optimized           = true
  monitoring              = true
  disable_api_termination = var.termination_protection

  primary_network_interface {
    network_interface_id = aws_network_interface.this[each.key].id
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
    instance_metadata_tags      = "disabled"
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.root_volume_size
    encrypted             = true
    kms_key_id            = var.kms_key_arn
    delete_on_termination = true
  }

  user_data = templatefile("${path.module}/templates/user-data.sh.tftpl", {
    node_id          = each.key
    region           = local.region
    parameter_prefix = local.parameter_prefix
    sync_script      = file("${path.module}/templates/afluem-sync.sh")
  })

  tags = {
    Name        = "${var.name}-delivery-${each.key}"
    afluem-node = each.key
  }

  lifecycle {
    ignore_changes = [ami, user_data]
  }

  depends_on = [
    aws_eip.primary,
    aws_iam_role_policy.node,
    aws_iam_role_policy_attachment.ssm,
    aws_ssm_parameter.image,
    aws_ssm_parameter.environment,
    aws_ssm_parameter.secrets,
    aws_ssm_parameter.unit,
    aws_ssm_parameter.cloudwatch_agent,
    aws_ssm_parameter.prometheus,
  ]
}

data "aws_iam_policy_document" "ip_management" {
  statement {
    sid       = "PrivateAddressesOnTheDeliveryInterfaces"
    actions   = ["ec2:AssignPrivateIpAddresses", "ec2:UnassignPrivateIpAddresses", "ec2:AssociateAddress"]
    resources = [for eni in aws_network_interface.this : eni.arn]
  }

  statement {
    sid       = "AllocateTaggedElasticIps"
    actions   = ["ec2:AllocateAddress"]
    resources = ["arn:${local.partition}:ec2:${local.region}:${local.account_id}:elastic-ip/*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/afluem"
      values   = ["sending"]
    }

    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"
      values   = ["afluem", "afluem-ip"]
    }
  }

  statement {
    sid       = "TagOnlyWhenAllocating"
    actions   = ["ec2:CreateTags"]
    resources = ["arn:${local.partition}:ec2:${local.region}:${local.account_id}:elastic-ip/*"]

    condition {
      test     = "StringEquals"
      variable = "ec2:CreateAction"
      values   = ["AllocateAddress"]
    }
  }

  statement {
    sid       = "UseOnlyAfluemElasticIps"
    actions   = ["ec2:AssociateAddress", "ec2:ModifyAddressAttribute", "ec2:ReleaseAddress"]
    resources = ["arn:${local.partition}:ec2:${local.region}:${local.account_id}:elastic-ip/*"]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/afluem"
      values   = ["sending"]
    }
  }

  statement {
    sid       = "ReadForTheReconciler"
    actions   = ["ec2:DescribeAddresses", "ec2:DescribeAddressesAttribute", "ec2:DescribeNetworkInterfaces"]
    resources = ["*"]
  }
}
