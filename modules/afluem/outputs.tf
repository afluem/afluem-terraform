output "public_url" {
  description = "AFLUEM_PUBLIC_URL: the console, the API under /v1, MCP under /mcp and the docs under /docs."
  value       = local.public_url
}

output "track_hostname" {
  description = "track.<hostname>: the name every customer tracking subdomain CNAMEs to, an alias of the track load balancer."
  value       = local.track_hostname
}

output "image" {
  description = "Image every role runs."
  value       = local.image
}

output "migrate_image" {
  description = "Image the migration task runs."
  value       = local.migrate_image
}

output "ecs_cluster_name" {
  description = "ECS cluster of the edge, track and jobs roles."
  value       = aws_ecs_cluster.this.name
}

output "service_names" {
  description = "ECS service of each Fargate role."
  value = {
    edge  = module.edge.service_name
    track = module.track.service_name
    jobs  = module.jobs.service_name
  }
}

output "load_balancers" {
  description = "DNS name of the edge and track load balancers."
  value = {
    edge  = module.edge.load_balancer.dns_name
    track = module.track.load_balancer.dns_name
  }
}

output "delivery_nodes" {
  description = "Each delivery node: instance, network interface Afluem adds sending addresses to, and primary Elastic IP."
  value = { for id, instance in module.delivery.instance_ids : id => {
    instance_id          = instance
    network_interface_id = module.delivery.network_interface_ids[id]
    primary_public_ip    = module.delivery.primary_public_ips[id]
  } }
}

output "delivery_image_parameter" {
  description = "SSM parameter with the image the delivery nodes start; the upgrade runbook restarts nodes after it changes."
  value       = module.delivery.image_parameter_name
}

output "aws_principal_arn" {
  description = "AFLUEM_AWS_PRINCIPAL_ARN: the role provider connection trust policies name."
  value       = aws_iam_role.app.arn
}

output "nat_public_ips" {
  description = "Addresses the edge, track and jobs roles egress from, for webhook receivers that filter by source."
  value       = module.network.nat_public_ips
}

output "kms_key_arn" {
  description = "KMS key of the deployment; encrypt the secrets of secret_environment with it."
  value       = module.secrets.kms_key_arn
}

output "secret_key_secret_name" {
  description = "Secrets Manager secret holding AFLUEM_SECRET_KEY; escrow it with docs/runbooks/secret-key.md."
  value       = module.secrets.secret_key_secret_name
}

output "database_identifier" {
  description = "RDS instance identifier, for the restore runbook."
  value       = module.database.identifier
}

output "alarm_topic_arn" {
  description = "SNS topic every alarm notifies."
  value       = module.observability.alarm_topic_arn
}

output "reverse_dns" {
  description = "Reverse DNS each delivery node's primary Elastic IP needs."
  value       = module.dns.reverse_dns
}

output "migrate_task" {
  description = "What runs afluem migrate as a one-off Fargate task before an upgrade: task definition, subnets and security group. docs/runbooks/upgrade.md uses it."
  value = {
    cluster            = aws_ecs_cluster.this.name
    task_definition    = aws_ecs_task_definition.migrate.arn
    subnet_ids         = module.network.private_subnet_ids
    security_group_ids = [module.jobs.security_group_id]
  }
}
