module "afluem" {
  source = "../../modules/afluem"

  name                 = var.name
  zone_id              = var.zone_id
  hostname             = var.hostname
  public_hostname      = var.public_hostname
  submission_hostname  = var.submission_hostname
  afluem_version       = var.afluem_version
  image_digest         = var.image_digest
  migrate_version      = var.migrate_version
  migrate_image_digest = var.migrate_image_digest
  acme_email           = var.acme_email
  delivery_nodes       = var.delivery_nodes
  alarm_emails         = var.alarm_emails

  secret_replica_regions   = var.secret_replica_regions
  set_delivery_reverse_dns = var.set_delivery_reverse_dns
  spf_ip4                  = var.spf_ip4
  environment              = var.environment
  secret_environment       = var.secret_environment

  deletion_protection        = var.deletion_protection
  mta_sts_policy_id          = var.mta_sts_policy_id
  database                   = var.database
  services                   = var.services
  az_count                   = var.az_count
  nat_gateway_per_az         = var.nat_gateway_per_az
  delivery_instance_type     = var.delivery_instance_type
  delivery_ami_ssm_parameter = var.delivery_ami_ssm_parameter
  cpu_architecture           = var.cpu_architecture
  log_retention_days         = var.log_retention_days
  access_logs_bucket         = var.access_logs_bucket
  container_insights         = var.container_insights

  queue_depth_threshold              = var.queue_depth_threshold
  queue_oldest_age_threshold_seconds = var.queue_oldest_age_threshold_seconds
  provider_connection_role_arns      = var.provider_connection_role_arns
}
