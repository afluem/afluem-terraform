output "service_name" {
  description = "Name of the ECS service."
  value       = aws_ecs_service.this.name
}

output "task_definition_arn" {
  description = "ARN of the task definition revision the service runs."
  value       = aws_ecs_task_definition.this.arn
}

output "task_role_name" {
  description = "Name of the IAM role the tasks run as."
  value       = local.task_role_name
}

output "execution_role_arn" {
  description = "ARN of the task execution role."
  value       = aws_iam_role.execution.arn
}

output "security_group_id" {
  description = "Security group of the tasks."
  value       = aws_security_group.task.id
}

output "load_balancer" {
  description = "The role's Network Load Balancer: ARN suffix, DNS name and hosted zone ID; null without listeners."
  value = local.has_nlb ? {
    arn_suffix = aws_lb.this[0].arn_suffix
    dns_name   = aws_lb.this[0].dns_name
    zone_id    = aws_lb.this[0].zone_id
  } : null
}

output "target_group_arn_suffixes" {
  description = "ARN suffix of each target group, keyed by container port."
  value       = { for port, tg in aws_lb_target_group.this : port => tg.arn_suffix }
}
