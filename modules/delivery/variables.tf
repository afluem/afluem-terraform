variable "name" {
  description = "Name of the Afluem deployment, used as the prefix of every resource name."
  type        = string
}

variable "nodes" {
  description = "Delivery nodes keyed by node ID (AFLUEM_NODE_ID), each in a public subnet. The ID is part of resource names and must stay stable: renaming a node replaces its instance, interface and primary Elastic IP."
  type = map(object({
    subnet_id     = string
    instance_type = optional(string)
  }))

  validation {
    condition     = length(var.nodes) >= 1
    error_message = "nodes needs at least one delivery node."
  }

  validation {
    condition     = alltrue([for k in keys(var.nodes) : can(regex("^[a-z0-9][a-z0-9-]{0,15}$", k))])
    error_message = "Each node ID must be 1 to 16 lowercase letters, digits or hyphens, starting with a letter or digit, such as node-a."
  }
}

variable "instance_type" {
  description = "EC2 instance type of a node that sets none. Its IPv4 addresses per interface cap the sending addresses of the node."
  type        = string
  default     = "m7g.large"
}

variable "ami_ssm_parameter" {
  description = "Public SSM parameter that names the Amazon Linux 2023 AMI; its architecture must match instance_type. Terraform ignores later AMI changes; the upgrade runbook replaces a node on purpose."
  type        = string
  default     = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64"
}

variable "root_volume_size" {
  description = "Root volume size in GiB."
  type        = number
  default     = 30
}

variable "termination_protection" {
  description = "Refuse to terminate a node through the API."
  type        = bool
  default     = true
}

variable "vpc_id" {
  description = "ID of the VPC."
  type        = string
}

variable "database_security_group_id" {
  description = "Security group of the database the nodes connect to."
  type        = string
}

variable "image" {
  description = "Container image of Afluem, by tag and digest. Changing it updates an SSM parameter; nodes pick it up on restart (docs/runbooks/upgrade.md)."
  type        = string
}

variable "environment" {
  description = "Plain environment of the container. The module sets AFLUEM_MODES, AFLUEM_ADMIN_ADDR (loopback) and AFLUEM_NODE_ID."
  type        = map(string)
  default     = {}
}

variable "secrets" {
  description = "Environment variables read from Secrets Manager when the service starts, name to secret ARN."
  type        = map(string)
}

variable "kms_key_arn" {
  description = "ARN of the KMS key that encrypts the secrets and the root volume."
  type        = string
}

variable "admin_port" {
  description = "Port of the admin listener on the loopback interface, scraped by the CloudWatch agent."
  type        = number
  default     = 9090
}

variable "stop_timeout_seconds" {
  description = "Seconds the container gets to finish sessions after SIGTERM."
  type        = number
  default     = 45
}

variable "log_group_name" {
  description = "CloudWatch log group of the container."
  type        = string
}

variable "metrics" {
  description = "CloudWatch agent settings: the log group and namespace of the scraped Prometheus metrics, their declarations, and the namespace of host metrics."
  type = object({
    log_group_name = string
    namespace      = string
    host_namespace = string
    declarations = list(object({
      source_labels    = list(string)
      label_matcher    = string
      dimensions       = list(list(string))
      metric_selectors = list(string)
    }))
  })
}
