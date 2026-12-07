variable "name" {
  description = "Name of the Afluem deployment, used as the prefix of every resource name."
  type        = string
}

variable "role" {
  description = "Afluem role the service runs, set as AFLUEM_MODES: edge, track or jobs. Delivery runs on EC2 through the delivery module."
  type        = string

  validation {
    condition     = contains(["edge", "track", "jobs"], var.role)
    error_message = "role must be edge, track or jobs; delivery nodes use the delivery module."
  }
}

variable "image" {
  description = "Container image of Afluem, by tag and digest, such as ghcr.io/afluem/afluem:v0.1.0@sha256:..."
  type        = string
}

variable "cluster_arn" {
  description = "ARN of the ECS cluster."
  type        = string
}

variable "cluster_name" {
  description = "Name of the ECS cluster, for the autoscaling target."
  type        = string
}

variable "vpc_id" {
  description = "ID of the VPC."
  type        = string
}

variable "subnet_ids" {
  description = "Private subnet IDs the tasks run in, in at least two Availability Zones."
  type        = list(string)

  validation {
    condition     = length(var.subnet_ids) >= 2
    error_message = "subnet_ids needs subnets in at least two Availability Zones."
  }
}

variable "public_subnet_ids" {
  description = "Public subnet IDs of the Network Load Balancer. Ignored when listeners is empty."
  type        = list(string)
  default     = []
}

variable "listeners" {
  description = "Public listeners of the role's Network Load Balancer: the port clients connect to, TCP or TLS (TLS ends at the load balancer with certificate_arn), and the container port it forwards to. Empty creates no load balancer."
  type = list(object({
    port        = number
    protocol    = string
    target_port = number
  }))
  default = []

  validation {
    condition     = alltrue([for l in var.listeners : contains(["TCP", "TLS"], l.protocol)])
    error_message = "Each listener protocol must be TCP or TLS."
  }
}

variable "certificate_arn" {
  description = "ACM certificate of the TLS listeners."
  type        = string
  default     = null
}

variable "ssl_policy" {
  description = "Security policy of the TLS listeners."
  type        = string
  default     = "ELBSecurityPolicy-TLS13-1-2-2021-06"
}

variable "access_logs_bucket" {
  description = "S3 bucket for the load balancer's access logs; null keeps them off."
  type        = string
  default     = null
}

variable "deletion_protection" {
  description = "Refuse to delete the load balancer."
  type        = bool
  default     = true
}

variable "environment" {
  description = "Plain environment variables of the container. The module sets AFLUEM_MODES and AFLUEM_ADMIN_ADDR."
  type        = map(string)
  default     = {}
}

variable "secrets" {
  description = "Environment variables injected from Secrets Manager, name to secret ARN."
  type        = map(string)
  default     = {}
}

variable "kms_key_arn" {
  description = "ARN of the KMS key that encrypts the injected secrets."
  type        = string
}

variable "task_role_name" {
  description = "Name of an existing IAM role the tasks run as, when several roles share one AWS identity. Null creates a role for this service."
  type        = string
  default     = null
}

variable "database_security_group_id" {
  description = "Security group of the database the tasks connect to."
  type        = string
}

variable "egress_tcp_ports" {
  description = "TCP ports the tasks may open to the internet. 443 reaches AWS APIs, ACME and HTTPS webhooks."
  type        = list(number)
  default     = [443]
}

variable "admin_port" {
  description = "Port of the admin listener (/healthz, /readyz, /metrics), set as AFLUEM_ADMIN_ADDR. Only the load balancer health checks and the metrics sidecar reach it."
  type        = number
  default     = 9090
}

variable "log_group_name" {
  description = "CloudWatch log group of the containers."
  type        = string
}

variable "metrics" {
  description = "Prometheus scrape of the admin listener by the CloudWatch agent sidecar: its image, the log group of the embedded metric format, the namespace and the metric declarations."
  type = object({
    agent_image    = string
    log_group_name = string
    namespace      = string
    declarations = list(object({
      source_labels    = list(string)
      label_matcher    = string
      dimensions       = list(list(string))
      metric_selectors = list(string)
    }))
  })
}

variable "cpu" {
  description = "Fargate task CPU units."
  type        = number
  default     = 512
}

variable "memory" {
  description = "Fargate task memory in MiB."
  type        = number
  default     = 1024
}

variable "cpu_architecture" {
  description = "ARM64 (Graviton) or X86_64; the Afluem image ships both."
  type        = string
  default     = "ARM64"

  validation {
    condition     = contains(["ARM64", "X86_64"], var.cpu_architecture)
    error_message = "cpu_architecture must be ARM64 or X86_64."
  }
}

variable "min_capacity" {
  description = "Fewest tasks; also the count the service starts with."
  type        = number
  default     = 2

  validation {
    condition     = var.min_capacity >= 1
    error_message = "min_capacity must be at least 1."
  }
}

variable "max_capacity" {
  description = "Most tasks the CPU target may scale out to."
  type        = number
  default     = 6
}

variable "cpu_target_percent" {
  description = "Average CPU utilization the service scales to keep."
  type        = number
  default     = 60
}

variable "stop_timeout_seconds" {
  description = "Seconds a container gets to drain after SIGTERM before SIGKILL, at most 120 on Fargate."
  type        = number
  default     = 45
}
