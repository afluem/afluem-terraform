variable "name" {
  description = "Name of the Afluem deployment, used as the prefix of every resource name."
  type        = string
}

variable "kms_key_arn" {
  description = "ARN of the KMS key that encrypts the log groups and the alarm topic."
  type        = string
}

variable "roles" {
  description = "Roles that get a log group /afluem/<name>/<role>."
  type        = list(string)
  default     = ["edge", "track", "jobs", "delivery"]
}

variable "log_retention_days" {
  description = "Days the role log groups keep events."
  type        = number
  default     = 365
}

variable "metrics_log_retention_days" {
  description = "Days the embedded-metric-format log group keeps the raw scrapes; the metrics themselves stay in CloudWatch."
  type        = number
  default     = 365
}

variable "metrics_namespace" {
  description = "CloudWatch namespace of the Prometheus metrics scraped from the admin listeners."
  type        = string
  default     = "Afluem"
}

variable "alarm_emails" {
  description = "Email addresses subscribed to the alarm topic; each confirms its subscription by email."
  type        = set(string)
  default     = []
}

variable "database_identifier" {
  description = "RDS instance identifier."
  type        = string
}

variable "database_cpu_threshold" {
  description = "PostgreSQL CPU percent that raises the alarm."
  type        = number
  default     = 80
}

variable "database_free_storage_gib" {
  description = "Free storage in GiB under which the alarm fires."
  type        = number
  default     = 10
}

variable "database_freeable_memory_mib" {
  description = "Freeable memory in MiB under which the alarm fires."
  type        = number
  default     = 256
}

variable "target_groups" {
  description = "Load balancer target groups to watch, keyed by a static label such as edge-8080, each with the ARN suffixes of its load balancer and target group."
  type = map(object({
    load_balancer = string
    target_group  = string
  }))
  default = {}
}

variable "delivery_instance_ids" {
  description = "Instance ID of each delivery node, keyed by node ID."
  type        = map(string)
  default     = {}
}

variable "queue_depth_threshold" {
  description = "Queued messages above which the queue depth alarm fires."
  type        = number
  default     = 50000
}

variable "queue_oldest_age_threshold_seconds" {
  description = "Age in seconds of the oldest queued message above which the queue age alarm fires; Afluem returns a message as expired after AFLUEM_SEND_GIVE_UP_AFTER (72 h by default)."
  type        = number
  default     = 86400
}

variable "ecs_cluster_name" {
  description = "ECS cluster of the Fargate roles, for the RunningTaskCount alarms."
  type        = string
  default     = null
}

variable "ecs_services" {
  description = "Fargate services keyed by role, each with its ECS service name and min_capacity: one metrics absence alarm per role and, with running_task_alarms, one RunningTaskCount alarm."
  type = map(object({
    service_name = string
    min_capacity = number
  }))
  default = {}
}

variable "running_task_alarms" {
  description = "Alarm on the Container Insights metric RunningTaskCount of each service in ecs_services. Needs Container Insights on the cluster; without it the metric is missing and the alarms fire."
  type        = bool
  default     = true

  validation {
    condition     = !var.running_task_alarms || length(var.ecs_services) == 0 || var.ecs_cluster_name != null
    error_message = "running_task_alarms needs ecs_cluster_name."
  }
}
