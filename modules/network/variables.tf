variable "name" {
  description = "Name of the Afluem deployment, used as the prefix of every resource name."
  type        = string
}

variable "cidr_block" {
  description = "IPv4 CIDR block of the VPC. The module carves /24 subnets from it, so use a /16."
  type        = string
  default     = "10.40.0.0/16"

  validation {
    condition     = can(cidrhost(var.cidr_block, 0)) && tonumber(split("/", var.cidr_block)[1]) <= 16
    error_message = "cidr_block must be a valid IPv4 CIDR of /16 or larger, such as 10.40.0.0/16."
  }
}

variable "az_count" {
  description = "Number of Availability Zones the subnets span. At least 2, so the database can run Multi-AZ."
  type        = number
  default     = 2

  validation {
    condition     = var.az_count >= 2 && var.az_count <= 6
    error_message = "az_count must be between 2 and 6."
  }
}

variable "nat_gateway_per_az" {
  description = "One NAT gateway per Availability Zone (true) or a single shared one (false, cheaper, loses egress of the private subnets when its zone fails). Only the edge, track and jobs tasks egress through NAT; delivery nodes use their own Elastic IPs."
  type        = bool
  default     = true
}

variable "interface_endpoints" {
  description = "AWS services reached through interface VPC endpoints instead of NAT, such as logs and secretsmanager. Each endpoint costs per hour and Availability Zone; add one when its NAT traffic costs more."
  type        = set(string)
  default     = ["logs", "secretsmanager"]
}

variable "kms_key_arn" {
  description = "ARN of the KMS key that encrypts the flow log group."
  type        = string
}

variable "flow_log_retention_days" {
  description = "Days the VPC flow log group keeps rejected-traffic records."
  type        = number
  default     = 365
}
