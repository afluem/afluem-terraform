output "reverse_dns" {
  description = "Reverse DNS each delivery node's primary Elastic IP needs, keyed by node ID. Sending addresses get o<n> names from Afluem itself."
  value       = { for k, ip in var.delivery_public_ips : k => { ip = ip, name = var.hostname, set_by_terraform = var.set_delivery_reverse_dns } }
}

output "public_url" {
  description = "AFLUEM_PUBLIC_URL."
  value       = "https://${var.public_hostname}"
}
