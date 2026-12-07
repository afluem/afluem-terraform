data "aws_region" "current" {}

data "aws_partition" "current" {}

locals {
  region    = data.aws_region.current.region
  partition = data.aws_partition.current.partition

  alarm_actions = [aws_sns_topic.alarms.arn]
}

resource "aws_cloudwatch_log_group" "role" {
  for_each = toset(var.roles)

  name              = "/afluem/${var.name}/${each.key}"
  retention_in_days = var.log_retention_days
  kms_key_id        = var.kms_key_arn
}

resource "aws_cloudwatch_log_group" "metrics" {
  name              = "/afluem/${var.name}/metrics"
  retention_in_days = var.metrics_log_retention_days
  kms_key_id        = var.kms_key_arn
}

resource "aws_sns_topic" "alarms" {
  name              = "${var.name}-alarms"
  kms_master_key_id = var.kms_key_arn
}

resource "aws_sns_topic_subscription" "email" {
  for_each = var.alarm_emails

  topic_arn = aws_sns_topic.alarms.arn
  protocol  = "email"
  endpoint  = each.key
}

resource "aws_cloudwatch_metric_alarm" "rds_cpu" {
  alarm_name          = "${var.name}-database-cpu"
  alarm_description   = "PostgreSQL CPU above ${var.database_cpu_threshold}% for 15 minutes. Check Performance Insights for the top queries."
  namespace           = "AWS/RDS"
  metric_name         = "CPUUtilization"
  dimensions          = { DBInstanceIdentifier = var.database_identifier }
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 3
  threshold           = var.database_cpu_threshold
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "missing"
  alarm_actions       = local.alarm_actions
  ok_actions          = local.alarm_actions
}

resource "aws_cloudwatch_metric_alarm" "rds_storage" {
  alarm_name          = "${var.name}-database-free-storage"
  alarm_description   = "PostgreSQL free storage below ${var.database_free_storage_gib} GiB. Storage autoscaling stops at max_allocated_storage; raise it or check retention settings."
  namespace           = "AWS/RDS"
  metric_name         = "FreeStorageSpace"
  dimensions          = { DBInstanceIdentifier = var.database_identifier }
  statistic           = "Minimum"
  period              = 300
  evaluation_periods  = 1
  threshold           = var.database_free_storage_gib * 1073741824
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "breaching"
  alarm_actions       = local.alarm_actions
  ok_actions          = local.alarm_actions
}

resource "aws_cloudwatch_metric_alarm" "rds_memory" {
  alarm_name          = "${var.name}-database-freeable-memory"
  alarm_description   = "PostgreSQL freeable memory below ${var.database_freeable_memory_mib} MiB for 15 minutes. Consider a larger instance class."
  namespace           = "AWS/RDS"
  metric_name         = "FreeableMemory"
  dimensions          = { DBInstanceIdentifier = var.database_identifier }
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 3
  threshold           = var.database_freeable_memory_mib * 1048576
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "missing"
  alarm_actions       = local.alarm_actions
  ok_actions          = local.alarm_actions
}

resource "aws_cloudwatch_metric_alarm" "target_unhealthy" {
  for_each = var.target_groups

  alarm_name          = "${var.name}-${each.key}-unhealthy-targets"
  alarm_description   = "A ${each.key} target fails /readyz on the admin port. Read the role's log group and the service's events."
  namespace           = "AWS/NetworkELB"
  metric_name         = "UnHealthyHostCount"
  dimensions          = { LoadBalancer = each.value.load_balancer, TargetGroup = each.value.target_group }
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 5
  datapoints_to_alarm = 3
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.alarm_actions
  ok_actions          = local.alarm_actions
}

resource "aws_cloudwatch_metric_alarm" "target_none_healthy" {
  for_each = var.target_groups

  alarm_name          = "${var.name}-${each.key}-no-healthy-target"
  alarm_description   = "No ${each.key} target is healthy: clients of this listener get no answer."
  namespace           = "AWS/NetworkELB"
  metric_name         = "HealthyHostCount"
  dimensions          = { LoadBalancer = each.value.load_balancer, TargetGroup = each.value.target_group }
  statistic           = "Minimum"
  period              = 60
  evaluation_periods  = 2
  threshold           = 1
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "breaching"
  alarm_actions       = local.alarm_actions
  ok_actions          = local.alarm_actions
}

resource "aws_cloudwatch_metric_alarm" "instance_status" {
  for_each = var.delivery_instance_ids

  alarm_name          = "${var.name}-delivery-${each.key}-instance-status"
  alarm_description   = "Delivery node ${each.key} fails its instance status check. Connect with Session Manager and read journalctl -u afluem."
  namespace           = "AWS/EC2"
  metric_name         = "StatusCheckFailed_Instance"
  dimensions          = { InstanceId = each.value }
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 3
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "breaching"
  alarm_actions       = local.alarm_actions
  ok_actions          = local.alarm_actions
}

resource "aws_cloudwatch_metric_alarm" "system_status" {
  for_each = var.delivery_instance_ids

  alarm_name          = "${var.name}-delivery-${each.key}-system-status"
  alarm_description   = "The host of delivery node ${each.key} fails its system status check; EC2 recovers the instance with the same interface and addresses."
  namespace           = "AWS/EC2"
  metric_name         = "StatusCheckFailed_System"
  dimensions          = { InstanceId = each.value }
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 2
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "missing"
  alarm_actions       = concat(local.alarm_actions, ["arn:${local.partition}:automate:${local.region}:ec2:recover"])
  ok_actions          = local.alarm_actions
}

resource "aws_cloudwatch_metric_alarm" "queue_depth" {
  alarm_name          = "${var.name}-queue-depth"
  alarm_description   = "More than ${var.queue_depth_threshold} messages wait in the delivery queue for 15 minutes. afluem_queue_messages{state=queued} is an estimate from PostgreSQL statistics, not a count. Check mailbox pauses, warm-up limits and the delivery nodes."
  namespace           = var.metrics_namespace
  metric_name         = "afluem_queue_messages"
  dimensions          = { deployment = var.name, state = "queued" }
  statistic           = "Maximum"
  period              = 300
  evaluation_periods  = 3
  threshold           = var.queue_depth_threshold
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.alarm_actions
  ok_actions          = local.alarm_actions
}

resource "aws_cloudwatch_metric_alarm" "queue_oldest_age" {
  alarm_name          = "${var.name}-queue-oldest-age"
  alarm_description   = "The oldest queued message is older than ${var.queue_oldest_age_threshold_seconds} s (afluem_queue_oldest_age_seconds, state queued) for 15 minutes; past AFLUEM_SEND_GIVE_UP_AFTER it returns as expired. Check mailbox pauses, warm-up limits and the delivery nodes."
  namespace           = var.metrics_namespace
  metric_name         = "afluem_queue_oldest_age_seconds"
  dimensions          = { deployment = var.name, state = "queued" }
  statistic           = "Maximum"
  period              = 300
  evaluation_periods  = 3
  threshold           = var.queue_oldest_age_threshold_seconds
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.alarm_actions
  ok_actions          = local.alarm_actions
}

resource "aws_cloudwatch_metric_alarm" "queue_metrics_absent" {
  alarm_name          = "${var.name}-queue-metrics-absent"
  alarm_description   = "No jobs task reported afluem_queue_messages for 10 minutes: the jobs role is down, its CloudWatch agent stopped scraping, or it cannot read the database (afluem_state_scrape_success). The queue alarms cannot fire meanwhile."
  namespace           = var.metrics_namespace
  metric_name         = "afluem_queue_messages"
  dimensions          = { deployment = var.name, state = "queued" }
  statistic           = "SampleCount"
  period              = 300
  evaluation_periods  = 2
  threshold           = 1
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "breaching"
  alarm_actions       = local.alarm_actions
  ok_actions          = local.alarm_actions
}

resource "aws_cloudwatch_metric_alarm" "role_metrics_absent" {
  for_each = var.ecs_services

  alarm_name          = "${var.name}-${each.key}-metrics-absent"
  alarm_description   = "No ${each.key} task reported afluem_database_max_connections for 10 minutes: every ${each.key} task is down or its CloudWatch agent sidecar stopped scraping."
  namespace           = var.metrics_namespace
  metric_name         = "afluem_database_max_connections"
  dimensions          = { deployment = var.name, role = each.key }
  statistic           = "SampleCount"
  period              = 300
  evaluation_periods  = 2
  threshold           = 1
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "breaching"
  alarm_actions       = local.alarm_actions
  ok_actions          = local.alarm_actions
}

resource "aws_cloudwatch_metric_alarm" "node_metrics_absent" {
  for_each = var.delivery_instance_ids

  alarm_name          = "${var.name}-delivery-${each.key}-metrics-absent"
  alarm_description   = "Delivery node ${each.key} reported no afluem_database_max_connections for 10 minutes: afluem.service is down, the node never finished its first boot, or the CloudWatch agent stopped. Connect with Session Manager and read journalctl -u afluem and /var/log/cloud-init-output.log."
  namespace           = var.metrics_namespace
  metric_name         = "afluem_database_max_connections"
  dimensions          = { deployment = var.name, role = "delivery", node = each.key }
  statistic           = "SampleCount"
  period              = 300
  evaluation_periods  = 2
  threshold           = 1
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "breaching"
  alarm_actions       = local.alarm_actions
  ok_actions          = local.alarm_actions
}

resource "aws_cloudwatch_metric_alarm" "running_tasks" {
  for_each = var.running_task_alarms ? var.ecs_services : {}

  alarm_name          = "${var.name}-${each.key}-running-tasks"
  alarm_description   = "The ${each.key} service runs fewer than ${each.value.min_capacity} tasks (min_capacity) for 5 minutes. Read the service events and the stopped tasks' reasons."
  namespace           = "ECS/ContainerInsights"
  metric_name         = "RunningTaskCount"
  dimensions          = { ClusterName = var.ecs_cluster_name, ServiceName = each.value.service_name }
  statistic           = "Minimum"
  period              = 60
  evaluation_periods  = 5
  threshold           = each.value.min_capacity
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "breaching"
  alarm_actions       = local.alarm_actions
  ok_actions          = local.alarm_actions
}
