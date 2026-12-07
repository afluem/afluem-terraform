variable "zone_id" {
  description = "Route 53 hosted zone that holds every name below."
  type        = string
}

variable "hostname" {
  description = "AFLUEM_HOSTNAME, such as mail.example.com: HELO name, MX of DMARC, TLS-RPT and bounce mail, parent of the o<n> names of sending addresses. Its A records are the delivery nodes."
  type        = string
}

variable "public_hostname" {
  description = "Host name of the console, the API and MCP (AFLUEM_PUBLIC_URL), such as afluem.example.com; an alias of the edge load balancer."
  type        = string
}

variable "submission_hostname" {
  description = "AFLUEM_SUBMISSION_HOSTNAME, the SMTP submission name clients connect to on port 587, such as smtp.example.com; an alias of the edge load balancer."
  type        = string
}

variable "track_hostname" {
  description = "Host name every customer tracking subdomain CNAMEs to, such as track.mail.example.com; an alias of the track load balancer."
  type        = string
}

variable "edge_load_balancer" {
  description = "DNS name and hosted zone ID of the edge load balancer."
  type = object({
    dns_name = string
    zone_id  = string
  })
}

variable "track_load_balancer" {
  description = "DNS name and hosted zone ID of the track load balancer."
  type = object({
    dns_name = string
    zone_id  = string
  })
}

variable "delivery_public_ips" {
  description = "Primary Elastic IP of each delivery node, keyed by node ID."
  type        = map(string)
}

variable "delivery_allocation_ids" {
  description = "Allocation ID of each delivery node's primary Elastic IP, keyed by node ID."
  type        = map(string)
  default     = {}
}

variable "set_delivery_reverse_dns" {
  description = "Set the reverse DNS of each delivery node's primary Elastic IP to hostname. Turn on after the A record of hostname resolves; Amazon EC2 refuses it before."
  type        = bool
  default     = false
}

variable "spf_ip4" {
  description = "Every sending address of the instance, copied from Settings > Instance, published as the _spf.<hostname> record that each sending domain includes. Empty leaves the record to you."
  type        = list(string)
  default     = []
}

variable "mta_sts_policy_id" {
  description = "id of the _mta-sts.<hostname> record, as Afluem shows it for its inbound policy. Null leaves the record out."
  type        = string
  default     = null
}

variable "ttl" {
  description = "TTL in seconds of the records that are not aliases."
  type        = number
  default     = 300
}
