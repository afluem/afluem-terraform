# database

RDS for PostgreSQL 18, Multi-AZ, encrypted with the deployment key,
with point-in-time recovery for `backup_retention_days`, deletion
protection, Performance Insights, Enhanced Monitoring and log exports.

The master password comes from an ephemeral resource and reaches RDS and
the `AFLUEM_DATABASE_URL` secret through write-only arguments, so it is
never in the plan or the state. Raise `password_version` by one to
rotate it, then restart every role.

The parameter group sets `lock_timeout` 10 s,
`idle_in_transaction_session_timeout` 10 min, slow statements over 1 s,
DDL, lock waits, temp files and connections in the log, and
`rds.force_ssl`. `parameters` overrides any of them.

The module creates the log groups of the exports,
`/aws/rds/instance/<name>/postgresql` and `/upgrade`, with
`log_retention_days` and the deployment key, before the instance.
Afluem connects with the password in `AFLUEM_DATABASE_URL`, so IAM
database authentication is off. The final snapshot on delete is
`<name>-final-<8 hex>`, from a `random_id` created with the instance,
so a later deployment of the same name does not collide with it.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | ~> 1.17.2 |
| aws | 6.73.0 |
| random | 3.9.1 |

## Providers

| Name | Version |
| ---- | ------- |
| aws | 6.73.0 |
| random | 3.9.1 |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_cloudwatch_log_group.exports](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/cloudwatch_log_group) | resource |
| [aws_db_instance.this](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/db_instance) | resource |
| [aws_db_parameter_group.this](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/db_parameter_group) | resource |
| [aws_db_subnet_group.this](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/db_subnet_group) | resource |
| [aws_iam_role.monitoring](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/iam_role) | resource |
| [aws_iam_role_policy_attachment.monitoring](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/iam_role_policy_attachment) | resource |
| [aws_secretsmanager_secret_version.database_url](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/secretsmanager_secret_version) | resource |
| [aws_security_group.this](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/security_group) | resource |
| [aws_vpc_security_group_ingress_rule.clients](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/vpc_security_group_ingress_rule) | resource |
| [random_id.final_snapshot](https://registry.terraform.io/providers/hashicorp/random/3.9.1/docs/resources/id) | resource |
| [aws_iam_policy_document.monitoring_assume](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/data-sources/iam_policy_document) | data source |
| [aws_partition.current](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/data-sources/partition) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| client\_security\_group\_ids | Security groups allowed to reach PostgreSQL, keyed by a static label such as edge or delivery. | `map(string)` | n/a | yes |
| database\_url\_secret\_id | ID of the Secrets Manager secret the module writes AFLUEM\_DATABASE\_URL to. | `string` | n/a | yes |
| kms\_key\_arn | ARN of the KMS key that encrypts storage, snapshots and Performance Insights. | `string` | n/a | yes |
| name | Name of the Afluem deployment; also the RDS instance identifier. | `string` | n/a | yes |
| subnet\_ids | Database subnet IDs, in at least two Availability Zones. | `list(string)` | n/a | yes |
| vpc\_id | ID of the VPC. | `string` | n/a | yes |
| allocated\_storage | Initial storage in GiB. | `number` | `50` | no |
| apply\_immediately | Apply instance changes now instead of in the maintenance window. | `bool` | `false` | no |
| backup\_retention\_days | Days of automated backups, and so the point-in-time recovery window. | `number` | `14` | no |
| backup\_window | Daily UTC window of the automated backup, hh24:mi-hh24:mi. | `string` | `"03:00-04:00"` | no |
| database\_name | Name of the database Afluem uses. | `string` | `"afluem"` | no |
| deletion\_protection | Refuse to delete the instance. Turn off only to destroy a deployment on purpose. | `bool` | `true` | no |
| engine\_version | PostgreSQL major version, or major.minor. Minor versions upgrade in the maintenance window, so Terraform ignores later changes to this value; a major upgrade is a runbook step. | `string` | `"18"` | no |
| instance\_class | RDS instance class. | `string` | `"db.m7g.large"` | no |
| log\_retention\_days | Days the log groups of the exported PostgreSQL and upgrade logs keep events. | `number` | `365` | no |
| maintenance\_window | Weekly UTC maintenance window, ddd:hh24:mi-ddd:hh24:mi; must not overlap backup\_window. | `string` | `"sun:05:00-sun:06:00"` | no |
| max\_allocated\_storage | Upper bound in GiB of storage autoscaling. | `number` | `500` | no |
| multi\_az | Keep a synchronous standby in a second Availability Zone. Disable only outside production. | `bool` | `true` | no |
| parameters | PostgreSQL parameters merged over the module defaults, keyed by name. | ```map(object({ value = string apply_method = optional(string, "immediate") }))``` | `{}` | no |
| password\_version | Version of the master password. Raise it by one to generate a new password and write it to RDS and to the AFLUEM\_DATABASE\_URL secret in the same apply; then restart every role. | `number` | `1` | no |
| performance\_insights\_retention\_days | Days Performance Insights keeps data: 7 (free), or a multiple of 31 up to 731. | `number` | `7` | no |
| username | Master user name; Afluem connects as this user, which owns the database and may create the pg\_trgm extension. | `string` | `"afluem"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| address | Host name of the PostgreSQL endpoint. |
| identifier | RDS instance identifier, for alarms and the restore runbook. |
| port | Port of the PostgreSQL endpoint. |
| security\_group\_id | Security group of the database. |
<!-- END_TF_DOCS -->
