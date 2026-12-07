variable "name" {
  description = "Name of the Afluem deployment, used as the prefix of every resource name."
  type        = string
}

variable "recovery_window_in_days" {
  description = "Days a deleted secret stays recoverable. AFLUEM_SECRET_KEY cannot be regenerated, so keep the maximum."
  type        = number
  default     = 30

  validation {
    condition     = var.recovery_window_in_days >= 7 && var.recovery_window_in_days <= 30
    error_message = "recovery_window_in_days must be between 7 and 30, so a deleted AFLUEM_SECRET_KEY can be restored."
  }
}

variable "replica_regions" {
  description = "Regions that keep a read-only replica of both secrets, encrypted with the AWS managed key of Secrets Manager there. One Region outside the primary is the escrow copy the secret-key runbook relies on."
  type        = set(string)
  default     = []
}
