output "vpc_id" {
  description = "ID of the VPC."
  value       = aws_vpc.this.id
}

output "vpc_cidr_block" {
  description = "IPv4 CIDR block of the VPC."
  value       = aws_vpc.this.cidr_block
}

output "availability_zones" {
  description = "Availability Zones the subnets span, in subnet order."
  value       = local.azs
}

output "public_subnet_ids" {
  description = "IDs of the public subnets, one per Availability Zone, in availability_zones order. Load balancers and delivery nodes live here."
  value       = [for az in local.azs : aws_subnet.public[az].id]

  depends_on = [aws_route.public_internet, aws_route_table_association.public]
}

output "private_subnet_ids" {
  description = "IDs of the private subnets, one per Availability Zone, in availability_zones order. The edge, track and jobs tasks live here."
  value       = [for az in local.azs : aws_subnet.private[az].id]

  depends_on = [aws_route.private_nat, aws_route_table_association.private]
}

output "database_subnet_ids" {
  description = "IDs of the database subnets, which have no route to the internet."
  value       = [for az in local.azs : aws_subnet.database[az].id]
}

output "nat_public_ips" {
  description = "Public IPv4 addresses the private subnets egress from; allow-list them where a webhook receiver filters by source address."
  value       = [for eip in aws_eip.nat : eip.public_ip]
}
