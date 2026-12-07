variable "name" {
  description = "Name of the deployment, such as afluem-prod: the prefix of every resource name, the ECS cluster, the RDS identifier and the log group path."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,14}[a-z0-9]$", var.name))
    error_message = "name must be 3 to 16 lowercase letters, digits or hyphens, starting with a letter and not ending with a hyphen, such as afluem-prod; load balancer and target group names derive from it."
  }
}

variable "zone_id" {
  description = "Route 53 hosted zone that holds hostname, public_hostname, submission_hostname and track.<hostname>."
  type        = string
}

variable "hostname" {
  description = "AFLUEM_HOSTNAME, such as mail.example.com: the MTA name in HELO, MX of DMARC, TLS-RPT and bounce mail, and the parent of the o<n> names of sending addresses. Its A records are the delivery nodes."
  type        = string
}

variable "public_hostname" {
  description = "Host name of the console, the API, MCP and OAuth, such as afluem.example.com. AFLUEM_PUBLIC_URL is https://<public_hostname>."
  type        = string
}

variable "submission_hostname" {
  description = "AFLUEM_SUBMISSION_HOSTNAME: the name SMTP clients connect to on port 587, such as smtp.example.com. The jobs role orders its certificate over ACME HTTP-01, which edge answers on port 80 of this name."
  type        = string

  validation {
    condition     = length(distinct([var.hostname, var.public_hostname, "track.${var.hostname}"])) == 3 && !contains([var.hostname, "track.${var.hostname}"], var.submission_hostname)
    error_message = "hostname points to the delivery nodes, public_hostname and submission_hostname to the edge load balancer, and track.<hostname> to the track load balancer: public_hostname and submission_hostname must differ from hostname and from track.<hostname>."
  }
}

variable "image_repository" {
  description = "Repository of the Afluem image."
  type        = string
  default     = "ghcr.io/afluem/afluem"
}

variable "afluem_version" {
  description = "Afluem release tag every role runs, such as v0.1.0."
  type        = string

  validation {
    condition     = can(regex("^v[0-9]+\\.[0-9]+\\.[0-9]+$", var.afluem_version))
    error_message = "afluem_version must be a release tag such as v0.1.0; a moving tag cannot be rolled back."
  }
}

variable "image_digest" {
  description = "Manifest list digest of afluem_version, sha256:<64 hex>, from docker buildx imagetools inspect. Pins the image so a re-pushed tag cannot change what runs; required in production."
  type        = string
  default     = null

  validation {
    condition     = var.image_digest == null || can(regex("^sha256:[0-9a-f]{64}$", var.image_digest))
    error_message = "image_digest must be sha256: followed by 64 lowercase hex digits."
  }
}

variable "migrate_version" {
  description = "Release tag the migration task runs when it differs from afluem_version: set it to the new release first, run the task, then raise afluem_version (docs/runbooks/upgrade.md). Null runs afluem_version."
  type        = string
  default     = null

  validation {
    condition     = var.migrate_version == null || can(regex("^v[0-9]+\\.[0-9]+\\.[0-9]+$", var.migrate_version))
    error_message = "migrate_version must be a release tag such as v0.2.0."
  }
}

variable "migrate_image_digest" {
  description = "Manifest list digest of migrate_version, sha256:<64 hex>."
  type        = string
  default     = null

  validation {
    condition     = var.migrate_image_digest == null || can(regex("^sha256:[0-9a-f]{64}$", var.migrate_image_digest))
    error_message = "migrate_image_digest must be sha256: followed by 64 lowercase hex digits."
  }
}

variable "cpu_architecture" {
  description = "ARM64 (Graviton) or X86_64 for the Fargate roles; pick delivery_instance_type and delivery_ami_ssm_parameter of the same architecture."
  type        = string
  default     = "ARM64"

  validation {
    condition     = contains(["ARM64", "X86_64"], var.cpu_architecture)
    error_message = "cpu_architecture must be ARM64 or X86_64."
  }
}

variable "vpc_cidr_block" {
  description = "IPv4 CIDR block of the VPC, a /16."
  type        = string
  default     = "10.40.0.0/16"
}

variable "az_count" {
  description = "Availability Zones the subnets span, at least 2."
  type        = number
  default     = 2

  validation {
    condition     = var.az_count >= 2 && var.az_count <= 6
    error_message = "az_count must be between 2 and 6."
  }
}

variable "nat_gateway_per_az" {
  description = "One NAT gateway per Availability Zone (true) or one shared (false, cheaper)."
  type        = bool
  default     = true
}

variable "interface_endpoints" {
  description = "AWS services reached through interface VPC endpoints instead of NAT."
  type        = set(string)
  default     = ["logs", "secretsmanager"]
}

variable "database" {
  description = "PostgreSQL settings; see the database module for each field. Raise password_version by one to rotate the master password."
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
}

variable "services" {
  description = "Size and scaling bounds of the Fargate roles. Each scales on CPU between min_capacity and max_capacity."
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
}

variable "jobs_egress_tcp_ports" {
  description = "TCP ports the jobs role may open to the internet: 443 for AWS APIs and HTTPS webhooks, 80 for HTTP webhooks. Add a port a webhook endpoint uses."
  type        = list(number)
  default     = [443, 80]
}

variable "delivery_nodes" {
  description = "Delivery nodes keyed by node ID (AFLUEM_NODE_ID), each placed in the public subnet of one Availability Zone by index (0 is the first). Add a node with docs/runbooks/add-delivery-node.md."
  type = map(object({
    availability_zone_index = number
    instance_type           = optional(string)
  }))

  validation {
    condition     = length(var.delivery_nodes) >= 1
    error_message = "delivery_nodes needs at least one node, such as { node-a = { availability_zone_index = 0 } }."
  }

  validation {
    condition     = alltrue([for n in values(var.delivery_nodes) : n.availability_zone_index >= 0 && n.availability_zone_index < var.az_count])
    error_message = "Each delivery node's availability_zone_index must be between 0 and az_count - 1."
  }
}

variable "delivery_instance_type" {
  description = "EC2 instance type of a delivery node that sets none; its IPv4 addresses per interface cap the node's sending addresses."
  type        = string
  default     = "m7g.large"
}

variable "delivery_ami_ssm_parameter" {
  description = "Public SSM parameter of the Amazon Linux 2023 AMI of the delivery nodes, matching delivery_instance_type's architecture."
  type        = string
  default     = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64"
}

variable "acme_email" {
  description = "AFLUEM_ACME_EMAIL, the contact of the ACME account. Null registers it without one."
  type        = string
  default     = null
}

variable "environment" {
  description = "Extra environment variables of every role, applied last so they override the module's, such as AFLUEM_GITHUB_CLIENT_ID. AFLUEM_MODES cannot be overridden."
  type        = map(string)
  default     = {}
}

variable "secret_environment" {
  description = "Extra environment variables of every role read from Secrets Manager, name to secret ARN, such as AFLUEM_GITHUB_CLIENT_SECRET or AFLUEM_SPAMHAUS_DQS_KEY. The secrets must be encrypted with this deployment's KMS key (output kms_key_arn)."
  type        = map(string)
  default     = {}
}

variable "secret_replica_regions" {
  description = "Regions that keep a replica of AFLUEM_SECRET_KEY and AFLUEM_DATABASE_URL, the escrow copy of the secret-key runbook."
  type        = set(string)
  default     = []
}

variable "deletion_protection" {
  description = "Protect the database, the load balancers and the delivery nodes from deletion."
  type        = bool
  default     = true
}

variable "access_logs_bucket" {
  description = "S3 bucket for load balancer access logs; null keeps them off."
  type        = string
  default     = null
}

variable "log_retention_days" {
  description = "Days the role log groups and the exported PostgreSQL logs keep events."
  type        = number
  default     = 365

  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.log_retention_days)
    error_message = "log_retention_days must be a CloudWatch Logs retention: 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288 or 3653."
  }
}

variable "container_insights" {
  description = "Container Insights of the ECS cluster: enabled, enhanced or disabled. It feeds the RunningTaskCount alarms; disabled drops them. Billed as custom metrics and as log ingestion into /aws/ecs/containerinsights/<name>/performance; enhanced adds per-task and per-container metrics at a higher cost."
  type        = string
  default     = "enabled"

  validation {
    condition     = contains(["enabled", "enhanced", "disabled"], var.container_insights)
    error_message = "container_insights must be enabled, enhanced or disabled."
  }
}

variable "container_insights_log_retention_days" {
  description = "Days the Container Insights performance log group keeps its raw events."
  type        = number
  default     = 7
}

variable "alarm_emails" {
  description = "Email addresses subscribed to the alarm topic."
  type        = set(string)
  default     = []
}

variable "queue_depth_threshold" {
  description = "Queued messages (afluem_queue_messages, state queued) above which the queue depth alarm fires."
  type        = number
  default     = 50000
}

variable "queue_oldest_age_threshold_seconds" {
  description = "Age in seconds of the oldest queued message (afluem_queue_oldest_age_seconds) above which the queue age alarm fires; AFLUEM_SEND_GIVE_UP_AFTER expires a message after 72 h by default."
  type        = number
  default     = 86400
}

variable "provider_connection_role_arns" {
  description = "IAM roles the app role may assume for provider connections (sts:AssumeRole). Null allows any role in any account, arn:<partition>:iam::*:role/*, since each connection names its role at run time; list the connection roles to narrow it."
  type        = list(string)
  default     = null

  validation {
    condition     = var.provider_connection_role_arns == null || alltrue([for a in coalesce(var.provider_connection_role_arns, []) : can(regex("^arn:aws[a-z-]*:iam::([0-9]{12}|\\*):role/.+$", a))])
    error_message = "provider_connection_role_arns must be IAM role ARNs, such as arn:aws:iam::111122223333:role/afluem-ses."
  }
}

variable "set_delivery_reverse_dns" {
  description = "Set the reverse DNS of each delivery node's primary Elastic IP to hostname. Turn on after the first apply, once the A record of hostname resolves."
  type        = bool
  default     = false
}

variable "spf_ip4" {
  description = "Every sending address, copied from Settings > Instance, published as _spf.<hostname>. Empty leaves the record to you."
  type        = list(string)
  default     = []
}

variable "mta_sts_policy_id" {
  description = "id of the _mta-sts.<hostname> record as Afluem shows it; null leaves the record out."
  type        = string
  default     = null
}

variable "cloudwatch_agent_image" {
  description = "CloudWatch agent image of the metrics sidecar, by digest."
  type        = string
  default     = "public.ecr.aws/cloudwatch-agent/cloudwatch-agent:1.300074.0b1920@sha256:421a7991a3fbf9728823bfd83405e87211f0c46309cd2f2944ae2389105a9941"
}
