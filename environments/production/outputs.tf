output "public_url" {
  description = "Console and API URL."
  value       = module.afluem.public_url
}

output "track_hostname" {
  description = "Target of the tracking CNAME of every customer domain."
  value       = module.afluem.track_hostname
}

output "delivery_nodes" {
  description = "Instance, network interface and primary Elastic IP of each delivery node."
  value       = module.afluem.delivery_nodes
}

output "aws_principal_arn" {
  description = "AFLUEM_AWS_PRINCIPAL_ARN for provider connection trust policies."
  value       = module.afluem.aws_principal_arn
}

output "secret_key_secret_name" {
  description = "Secret holding AFLUEM_SECRET_KEY, to escrow."
  value       = module.afluem.secret_key_secret_name
}

output "migrate_task" {
  description = "Task definition, subnets and security group of the migration task."
  value       = module.afluem.migrate_task
}

output "migrate_image" {
  description = "Image the migration task runs."
  value       = module.afluem.migrate_image
}

output "delivery_image_parameter" {
  description = "SSM parameter with the delivery nodes' image."
  value       = module.afluem.delivery_image_parameter
}

output "ecs_cluster_name" {
  description = "ECS cluster of the Fargate roles."
  value       = module.afluem.ecs_cluster_name
}

output "service_names" {
  description = "ECS service of each Fargate role."
  value       = module.afluem.service_names
}

output "database_identifier" {
  description = "RDS instance identifier."
  value       = module.afluem.database_identifier
}

output "reverse_dns" {
  description = "Reverse DNS of each delivery node's primary Elastic IP."
  value       = module.afluem.reverse_dns
}
