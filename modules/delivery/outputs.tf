output "security_group_id" {
  description = "Security group of the delivery nodes."
  value       = aws_security_group.this.id
}

output "instance_ids" {
  description = "Instance ID of each node, keyed by node ID."
  value       = { for k, i in aws_instance.this : k => i.id }
}

output "network_interface_ids" {
  description = "Primary network interface of each node, keyed by node ID; Afluem adds the node's sending addresses to it."
  value       = { for k, eni in aws_network_interface.this : k => eni.id }
}

output "primary_public_ips" {
  description = "Primary Elastic IP of each node, keyed by node ID; the A records of the instance host name and mta-sts point to them."
  value       = { for k, eip in aws_eip.primary : k => eip.public_ip }
}

output "primary_allocation_ids" {
  description = "Allocation ID of each node's primary Elastic IP, keyed by node ID, for its reverse DNS."
  value       = { for k, eip in aws_eip.primary : k => eip.allocation_id }
}

output "ip_management_policy_json" {
  description = "IAM policy that lets the role running IP provisioning add sending addresses to these nodes, as docs/self-hosting/amazon-ec2 of Afluem scopes it."
  value       = data.aws_iam_policy_document.ip_management.json
}

output "image_parameter_name" {
  description = "SSM parameter holding the image the nodes run."
  value       = aws_ssm_parameter.image.name
}

output "role_name" {
  description = "IAM role of the delivery nodes."
  value       = aws_iam_role.this.name
}
