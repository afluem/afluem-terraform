output "log_group_names" {
  description = "Log group of each role, keyed by role."
  value       = { for role, lg in aws_cloudwatch_log_group.role : role => lg.name }
}

output "metrics_log_group_name" {
  description = "Log group the CloudWatch agents write embedded-metric-format scrapes to."
  value       = aws_cloudwatch_log_group.metrics.name
}

output "metrics_namespace" {
  description = "CloudWatch namespace of the scraped Prometheus metrics."
  value       = var.metrics_namespace
}

output "metric_declarations" {
  description = "Embedded metric format declarations the CloudWatch agents apply: which Prometheus metrics become CloudWatch metrics, and their dimensions."
  value = [
    {
      source_labels    = ["job"]
      label_matcher    = "^afluem$"
      dimensions       = [["deployment"], ["deployment", "role"]]
      metric_selectors = ["^afluem_database_max_connections$"]
    },
    {
      source_labels    = ["role"]
      label_matcher    = "^delivery$"
      dimensions       = [["deployment", "role", "node"]]
      metric_selectors = ["^afluem_database_max_connections$"]
    },
    {
      source_labels    = ["role"]
      label_matcher    = "^jobs$"
      dimensions       = [["deployment", "state"]]
      metric_selectors = ["^afluem_queue_messages$", "^afluem_queue_oldest_age_seconds$"]
    },
  ]
}

output "alarm_topic_arn" {
  description = "SNS topic every alarm notifies."
  value       = aws_sns_topic.alarms.arn
}
