variable "region" {
  description = "AWS Region of the deployment, such as us-east-1. Port 25 and the Elastic IP quota are per Region (docs/runbooks/port-25-and-eip-quota.md)."
  type        = string
}

variable "name" {
  description = "Name of the deployment, the prefix of every resource name."
  type        = string
  default     = "afluem-prod"
}

variable "zone_id" {
  description = "Route 53 hosted zone of the host names."
  type        = string
}

variable "hostname" {
  description = "AFLUEM_HOSTNAME, such as mail.example.com."
  type        = string
}

variable "public_hostname" {
  description = "Host name of the console and the API, such as afluem.example.com."
  type        = string
}

variable "submission_hostname" {
  description = "SMTP submission host name, such as smtp.example.com."
  type        = string
}

variable "afluem_version" {
  description = "Afluem release tag, such as v0.1.0."
  type        = string
}

variable "image_digest" {
  description = "Manifest list digest of afluem_version, sha256:<64 hex>."
  type        = string
}

variable "migrate_version" {
  description = "Release tag of the migration task during an upgrade; null runs afluem_version."
  type        = string
  default     = null
}

variable "migrate_image_digest" {
  description = "Manifest list digest of migrate_version."
  type        = string
  default     = null
}

variable "acme_email" {
  description = "Contact of the ACME account."
  type        = string
  default     = null
}

variable "delivery_nodes" {
  description = "Delivery nodes keyed by node ID, each with the index of its Availability Zone."
  type = map(object({
    availability_zone_index = number
    instance_type           = optional(string)
  }))
  default = {
    node-a = { availability_zone_index = 0 }
  }
}

variable "alarm_emails" {
  description = "Email addresses that receive alarms."
  type        = set(string)
  default     = []
}

variable "secret_replica_regions" {
  description = "Regions that keep a replica of the secrets, for escrow."
  type        = set(string)
  default     = []
}

variable "set_delivery_reverse_dns" {
  description = "Set the reverse DNS of the delivery nodes' primary Elastic IPs; turn on after the first apply."
  type        = bool
  default     = false
}

variable "spf_ip4" {
  description = "Every sending address, as Settings > Instance lists it."
  type        = list(string)
  default     = []
}

variable "environment" {
  description = "Extra environment variables of every role."
  type        = map(string)
  default     = {}
}

variable "secret_environment" {
  description = "Extra environment variables of every role from Secrets Manager, name to secret ARN."
  type        = map(string)
  default     = {}
}

variable "deletion_protection" {
  description = "Protect the database, the load balancers and the delivery nodes from deletion; turn off only for an apply that removes one on purpose."
  type        = bool
  default     = true
}

variable "mta_sts_policy_id" {
  description = "id of the _mta-sts.<hostname> record as Afluem shows it; null leaves the record out."
  type        = string
  default     = null
}

variable "database" {
  description = "PostgreSQL settings of the afluem module; raise password_version by one to rotate the master password."
  type = object({
    instance_class        = optional(string, "db.m7g.large")
    multi_az              = optional(bool, true)
    allocated_storage     = optional(number, 50)
    max_allocated_storage = optional(number, 500)
    backup_retention_days = optional(number, 14)
    password_version      = optional(number, 1)
    parameters = optional(map(object({
      value        = string
      apply_method = optional(string, "immediate")
    })), {})
  })
  default = {}

  validation {
    condition     = var.database.multi_az
    error_message = "database.multi_az must stay true in production."
  }

  validation {
    condition     = var.database.max_allocated_storage >= var.database.allocated_storage
    error_message = "database.max_allocated_storage must be at least database.allocated_storage."
  }
}

variable "services" {
  description = "Size and scaling bounds of the edge, track and jobs roles on Fargate."
  type = object({
    edge = optional(object({
      cpu          = optional(number, 512)
      memory       = optional(number, 1024)
      min_capacity = optional(number, 2)
      max_capacity = optional(number, 6)
    }), {})
    track = optional(object({
      cpu          = optional(number, 256)
      memory       = optional(number, 512)
      min_capacity = optional(number, 2)
      max_capacity = optional(number, 6)
    }), {})
    jobs = optional(object({
      cpu          = optional(number, 512)
      memory       = optional(number, 1024)
      min_capacity = optional(number, 2)
      max_capacity = optional(number, 4)
    }), {})
  })
  default = {}

  validation {
    condition     = alltrue([for s in [var.services.edge, var.services.track, var.services.jobs] : s.min_capacity >= 2 && s.max_capacity >= s.min_capacity])
    error_message = "Each service needs min_capacity of at least 2, so it spans two Availability Zones, and max_capacity of at least min_capacity."
  }
}

variable "az_count" {
  description = "Availability Zones the subnets span, 2 to 6."
  type        = number
  default     = 2

  validation {
    condition     = var.az_count >= 2 && var.az_count <= 6
    error_message = "az_count must be between 2 and 6."
  }
}

variable "nat_gateway_per_az" {
  description = "One NAT gateway per Availability Zone (true) or one shared (false: cheaper, but the private subnets lose egress when its zone fails)."
  type        = bool
  default     = true
}

variable "delivery_instance_type" {
  description = "EC2 instance type of a delivery node that sets none; same architecture as cpu_architecture."
  type        = string
  default     = "m7g.large"
}

variable "delivery_ami_ssm_parameter" {
  description = "Public SSM parameter of the Amazon Linux 2023 AMI of the delivery nodes, matching delivery_instance_type's architecture."
  type        = string
  default     = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64"
}

variable "cpu_architecture" {
  description = "ARM64 or X86_64 for the Fargate roles."
  type        = string
  default     = "ARM64"

  validation {
    condition     = contains(["ARM64", "X86_64"], var.cpu_architecture)
    error_message = "cpu_architecture must be ARM64 or X86_64."
  }
}

variable "log_retention_days" {
  description = "Days the role log groups and the exported PostgreSQL logs keep events."
  type        = number
  default     = 365
}

variable "access_logs_bucket" {
  description = "S3 bucket for load balancer access logs; null keeps them off."
  type        = string
  default     = null
}

variable "container_insights" {
  description = "Container Insights of the ECS cluster: enabled, enhanced or disabled; disabled drops the RunningTaskCount alarms."
  type        = string
  default     = "enabled"
}

variable "queue_depth_threshold" {
  description = "Queued messages above which the queue depth alarm fires."
  type        = number
  default     = 50000
}

variable "queue_oldest_age_threshold_seconds" {
  description = "Age in seconds of the oldest queued message above which the queue age alarm fires."
  type        = number
  default     = 86400
}

variable "provider_connection_role_arns" {
  description = "IAM roles the app role may assume for provider connections; null allows any role."
  type        = list(string)
  default     = null
}
