output "kms_key_arn" {
  description = "ARN of the customer managed KMS key of the deployment."
  value       = aws_kms_key.this.arn
}

output "secret_key_secret_arn" {
  description = "ARN of the secret holding AFLUEM_SECRET_KEY."
  value       = aws_secretsmanager_secret.secret_key.arn
}

output "secret_key_secret_name" {
  description = "Name of the secret holding AFLUEM_SECRET_KEY, for the escrow procedure."
  value       = aws_secretsmanager_secret.secret_key.name
}

output "database_url_secret_arn" {
  description = "ARN of the secret holding AFLUEM_DATABASE_URL."
  value       = aws_secretsmanager_secret.database_url.arn
}

output "database_url_secret_id" {
  description = "ID of the secret holding AFLUEM_DATABASE_URL, for the database module to write."
  value       = aws_secretsmanager_secret.database_url.id
}
