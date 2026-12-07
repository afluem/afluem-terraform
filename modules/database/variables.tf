variable "name" {
  description = "Name of the Afluem deployment; also the RDS instance identifier."
  type        = string
}

variable "vpc_id" {
  description = "ID of the VPC."
  type        = string
}

variable "subnet_ids" {
  description = "Database subnet IDs, in at least two Availability Zones."
  type        = list(string)

  validation {
    condition     = length(var.subnet_ids) >= 2
    error_message = "subnet_ids needs subnets in at least two Availability Zones for Multi-AZ."
  }
}

variable "client_security_group_ids" {
  description = "Security groups allowed to reach PostgreSQL, keyed by a static label such as edge or delivery."
  type        = map(string)
}

variable "kms_key_arn" {
  description = "ARN of the KMS key that encrypts storage, snapshots and Performance Insights."
  type        = string
}

variable "database_url_secret_id" {
  description = "ID of the Secrets Manager secret the module writes AFLUEM_DATABASE_URL to."
  type        = string
}

variable "password_version" {
  description = "Version of the master password. Raise it by one to generate a new password and write it to RDS and to the AFLUEM_DATABASE_URL secret in the same apply; then restart every role."
  type        = number
  default     = 1
}

variable "engine_version" {
  description = "PostgreSQL major version, or major.minor. Minor versions upgrade in the maintenance window, so Terraform ignores later changes to this value; a major upgrade is a runbook step."
  type        = string
  default     = "18"

  validation {
    condition     = tonumber(split(".", var.engine_version)[0]) >= 18
    error_message = "Afluem runs on PostgreSQL 18 or later."
  }
}

variable "instance_class" {
  description = "RDS instance class."
  type        = string
  default     = "db.m7g.large"
}

variable "multi_az" {
  description = "Keep a synchronous standby in a second Availability Zone. Disable only outside production."
  type        = bool
  default     = true
}

variable "allocated_storage" {
  description = "Initial storage in GiB."
  type        = number
  default     = 50
}

variable "max_allocated_storage" {
  description = "Upper bound in GiB of storage autoscaling."
  type        = number
  default     = 500
}

variable "database_name" {
  description = "Name of the database Afluem uses."
  type        = string
  default     = "afluem"
}

variable "username" {
  description = "Master user name; Afluem connects as this user, which owns the database and may create the pg_trgm extension."
  type        = string
  default     = "afluem"
}

variable "backup_retention_days" {
  description = "Days of automated backups, and so the point-in-time recovery window."
  type        = number
  default     = 14

  validation {
    condition     = var.backup_retention_days >= 7 && var.backup_retention_days <= 35
    error_message = "backup_retention_days must be between 7 and 35."
  }
}

variable "backup_window" {
  description = "Daily UTC window of the automated backup, hh24:mi-hh24:mi."
  type        = string
  default     = "03:00-04:00"
}

variable "maintenance_window" {
  description = "Weekly UTC maintenance window, ddd:hh24:mi-ddd:hh24:mi; must not overlap backup_window."
  type        = string
  default     = "sun:05:00-sun:06:00"
}

variable "deletion_protection" {
  description = "Refuse to delete the instance. Turn off only to destroy a deployment on purpose."
  type        = bool
  default     = true
}

variable "apply_immediately" {
  description = "Apply instance changes now instead of in the maintenance window."
  type        = bool
  default     = false
}

variable "performance_insights_retention_days" {
  description = "Days Performance Insights keeps data: 7 (free), or a multiple of 31 up to 731."
  type        = number
  default     = 7
}

variable "parameters" {
  description = "PostgreSQL parameters merged over the module defaults, keyed by name."
  type = map(object({
    value        = string
    apply_method = optional(string, "immediate")
  }))
  default = {}
}

variable "log_retention_days" {
  description = "Days the log groups of the exported PostgreSQL and upgrade logs keep events."
  type        = number
  default     = 365
}
