# afluem

One complete Afluem deployment on AWS: network, KMS key and secrets,
PostgreSQL, the edge, track and jobs roles on ECS Fargate behind Network
Load Balancers, the delivery nodes on EC2, DNS, logs and alarms. A
control plane instantiates it once per customer; `environments/production`
is an example.

| Role | Runs on | Public ports |
|---|---|---|
| edge | Fargate, private subnets | NLB 443 (TLS, ACM) and 80 to 8080, 587 to 2587 |
| track | Fargate, private subnets | NLB 80 to 8081, 443 (TCP passthrough) to 8443 |
| jobs | Fargate, private subnets | none |
| delivery | EC2, one per node, host network, public subnets | 25, 80, 443 on the node Elastic IPs |

Every role serves `/healthz`, `/readyz` and `/metrics` on 9090; only the
load balancer health checks and the CloudWatch agent reach it.

`container_insights` (default `enabled`) turns on Container Insights,
which feeds the `RunningTaskCount` alarm of each Fargate role. AWS bills
it as custom metrics per cluster and service and as log ingestion into
`/aws/ecs/containerinsights/<name>/performance`, which the module
creates with `container_insights_log_retention_days` and the deployment
key; `enhanced` adds task and container metrics at a higher cost, and
`disabled` drops the alarms.

`provider_connection_role_arns` narrows the `sts:AssumeRole` statement
of the app role; null keeps any role, since each provider connection
names its role at run time.

```hcl
module "afluem" {
  source = "../../modules/afluem"

  name                = "afluem-prod"
  zone_id             = "Z0123456789EXAMPLE"
  hostname            = "mail.example.com"
  public_hostname     = "afluem.example.com"
  submission_hostname = "smtp.example.com"
  afluem_version      = "v0.1.0"
  image_digest        = "sha256:..."
  delivery_nodes      = { node-a = { availability_zone_index = 0 } }
}
```

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | ~> 1.17.2 |
| aws | 6.73.0 |

## Providers

| Name | Version |
| ---- | ------- |
| aws | 6.73.0 |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| database | ../database | n/a |
| delivery | ../delivery | n/a |
| dns | ../dns | n/a |
| edge | ../service | n/a |
| jobs | ../service | n/a |
| network | ../network | n/a |
| observability | ../observability | n/a |
| secrets | ../secrets | n/a |
| track | ../service | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_acm_certificate.public](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/acm_certificate) | resource |
| [aws_acm_certificate_validation.public](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/acm_certificate_validation) | resource |
| [aws_cloudwatch_log_group.container_insights](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/cloudwatch_log_group) | resource |
| [aws_ecs_cluster.this](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/ecs_cluster) | resource |
| [aws_ecs_task_definition.migrate](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/ecs_task_definition) | resource |
| [aws_iam_role.app](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/iam_role) | resource |
| [aws_iam_role_policy.ip_management](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/iam_role_policy) | resource |
| [aws_iam_role_policy.provider_connections](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/iam_role_policy) | resource |
| [aws_route53_record.certificate_validation](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/route53_record) | resource |
| [aws_caller_identity.current](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/data-sources/caller_identity) | data source |
| [aws_iam_policy_document.app_assume](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.provider_connections](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/data-sources/iam_policy_document) | data source |
| [aws_partition.current](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/data-sources/partition) | data source |
| [aws_region.current](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/data-sources/region) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| afluem\_version | Afluem release tag every role runs, such as v0.1.0. | `string` | n/a | yes |
| delivery\_nodes | Delivery nodes keyed by node ID (AFLUEM\_NODE\_ID), each placed in the public subnet of one Availability Zone by index (0 is the first). Add a node with docs/runbooks/add-delivery-node.md. | ```map(object({ availability_zone_index = number instance_type = optional(string) }))``` | n/a | yes |
| hostname | AFLUEM\_HOSTNAME, such as mail.example.com: the MTA name in HELO, MX of DMARC, TLS-RPT and bounce mail, and the parent of the o<n> names of sending addresses. Its A records are the delivery nodes. | `string` | n/a | yes |
| name | Name of the deployment, such as afluem-prod: the prefix of every resource name, the ECS cluster, the RDS identifier and the log group path. | `string` | n/a | yes |
| public\_hostname | Host name of the console, the API, MCP and OAuth, such as afluem.example.com. AFLUEM\_PUBLIC\_URL is https://<public\_hostname>. | `string` | n/a | yes |
| submission\_hostname | AFLUEM\_SUBMISSION\_HOSTNAME: the name SMTP clients connect to on port 587, such as smtp.example.com. The jobs role orders its certificate over ACME HTTP-01, which edge answers on port 80 of this name. | `string` | n/a | yes |
| zone\_id | Route 53 hosted zone that holds hostname, public\_hostname, submission\_hostname and track.<hostname>. | `string` | n/a | yes |
| access\_logs\_bucket | S3 bucket for load balancer access logs; null keeps them off. | `string` | `null` | no |
| acme\_email | AFLUEM\_ACME\_EMAIL, the contact of the ACME account. Null registers it without one. | `string` | `null` | no |
| alarm\_emails | Email addresses subscribed to the alarm topic. | `set(string)` | `[]` | no |
| az\_count | Availability Zones the subnets span, at least 2. | `number` | `2` | no |
| cloudwatch\_agent\_image | CloudWatch agent image of the metrics sidecar, by digest. | `string` | `"public.ecr.aws/cloudwatch-agent/cloudwatch-agent:1.300074.0b1920@sha256:421a7991a3fbf9728823bfd83405e87211f0c46309cd2f2944ae2389105a9941"` | no |
| container\_insights | Container Insights of the ECS cluster: enabled, enhanced or disabled. It feeds the RunningTaskCount alarms; disabled drops them. Billed as custom metrics and as log ingestion into /aws/ecs/containerinsights/<name>/performance; enhanced adds per-task and per-container metrics at a higher cost. | `string` | `"enabled"` | no |
| container\_insights\_log\_retention\_days | Days the Container Insights performance log group keeps its raw events. | `number` | `7` | no |
| cpu\_architecture | ARM64 (Graviton) or X86\_64 for the Fargate roles; pick delivery\_instance\_type and delivery\_ami\_ssm\_parameter of the same architecture. | `string` | `"ARM64"` | no |
| database | PostgreSQL settings; see the database module for each field. Raise password\_version by one to rotate the master password. | ```object({ instance_class = optional(string, "db.m7g.large") multi_az = optional(bool, true) allocated_storage = optional(number, 50) max_allocated_storage = optional(number, 500) backup_retention_days = optional(number, 14) password_version = optional(number, 1) parameters = optional(map(object({ value = string apply_method = optional(string, "immediate") })), {}) })``` | `{}` | no |
| deletion\_protection | Protect the database, the load balancers and the delivery nodes from deletion. | `bool` | `true` | no |
| delivery\_ami\_ssm\_parameter | Public SSM parameter of the Amazon Linux 2023 AMI of the delivery nodes, matching delivery\_instance\_type's architecture. | `string` | `"/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64"` | no |
| delivery\_instance\_type | EC2 instance type of a delivery node that sets none; its IPv4 addresses per interface cap the node's sending addresses. | `string` | `"m7g.large"` | no |
| environment | Extra environment variables of every role, applied last so they override the module's, such as AFLUEM\_GITHUB\_CLIENT\_ID. AFLUEM\_MODES cannot be overridden. | `map(string)` | `{}` | no |
| image\_digest | Manifest list digest of afluem\_version, sha256:<64 hex>, from docker buildx imagetools inspect. Pins the image so a re-pushed tag cannot change what runs; required in production. | `string` | `null` | no |
| image\_repository | Repository of the Afluem image. | `string` | `"ghcr.io/afluem/afluem"` | no |
| interface\_endpoints | AWS services reached through interface VPC endpoints instead of NAT. | `set(string)` | ```[ "logs", "secretsmanager" ]``` | no |
| jobs\_egress\_tcp\_ports | TCP ports the jobs role may open to the internet: 443 for AWS APIs and HTTPS webhooks, 80 for HTTP webhooks. Add a port a webhook endpoint uses. | `list(number)` | ```[ 443, 80 ]``` | no |
| log\_retention\_days | Days the role log groups and the exported PostgreSQL logs keep events. | `number` | `365` | no |
| migrate\_image\_digest | Manifest list digest of migrate\_version, sha256:<64 hex>. | `string` | `null` | no |
| migrate\_version | Release tag the migration task runs when it differs from afluem\_version: set it to the new release first, run the task, then raise afluem\_version (docs/runbooks/upgrade.md). Null runs afluem\_version. | `string` | `null` | no |
| mta\_sts\_policy\_id | id of the \_mta-sts.<hostname> record as Afluem shows it; null leaves the record out. | `string` | `null` | no |
| nat\_gateway\_per\_az | One NAT gateway per Availability Zone (true) or one shared (false, cheaper). | `bool` | `true` | no |
| provider\_connection\_role\_arns | IAM roles the app role may assume for provider connections (sts:AssumeRole). Null allows any role in any account, arn:<partition>:iam::*:role/*, since each connection names its role at run time; list the connection roles to narrow it. | `list(string)` | `null` | no |
| queue\_depth\_threshold | Queued messages (afluem\_queue\_messages, state queued) above which the queue depth alarm fires. | `number` | `50000` | no |
| queue\_oldest\_age\_threshold\_seconds | Age in seconds of the oldest queued message (afluem\_queue\_oldest\_age\_seconds) above which the queue age alarm fires; AFLUEM\_SEND\_GIVE\_UP\_AFTER expires a message after 72 h by default. | `number` | `86400` | no |
| secret\_environment | Extra environment variables of every role read from Secrets Manager, name to secret ARN, such as AFLUEM\_GITHUB\_CLIENT\_SECRET or AFLUEM\_SPAMHAUS\_DQS\_KEY. The secrets must be encrypted with this deployment's KMS key (output kms\_key\_arn). | `map(string)` | `{}` | no |
| secret\_replica\_regions | Regions that keep a replica of AFLUEM\_SECRET\_KEY and AFLUEM\_DATABASE\_URL, the escrow copy of the secret-key runbook. | `set(string)` | `[]` | no |
| services | Size and scaling bounds of the Fargate roles. Each scales on CPU between min\_capacity and max\_capacity. | ```object({ edge = optional(object({ cpu = optional(number, 512) memory = optional(number, 1024) min_capacity = optional(number, 2) max_capacity = optional(number, 6) }), {}) track = optional(object({ cpu = optional(number, 256) memory = optional(number, 512) min_capacity = optional(number, 2) max_capacity = optional(number, 6) }), {}) jobs = optional(object({ cpu = optional(number, 512) memory = optional(number, 1024) min_capacity = optional(number, 2) max_capacity = optional(number, 4) }), {}) })``` | `{}` | no |
| set\_delivery\_reverse\_dns | Set the reverse DNS of each delivery node's primary Elastic IP to hostname. Turn on after the first apply, once the A record of hostname resolves. | `bool` | `false` | no |
| spf\_ip4 | Every sending address, copied from Settings > Instance, published as \_spf.<hostname>. Empty leaves the record to you. | `list(string)` | `[]` | no |
| vpc\_cidr\_block | IPv4 CIDR block of the VPC, a /16. | `string` | `"10.40.0.0/16"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| alarm\_topic\_arn | SNS topic every alarm notifies. |
| aws\_principal\_arn | AFLUEM\_AWS\_PRINCIPAL\_ARN: the role provider connection trust policies name. |
| database\_identifier | RDS instance identifier, for the restore runbook. |
| delivery\_image\_parameter | SSM parameter with the image the delivery nodes start; the upgrade runbook restarts nodes after it changes. |
| delivery\_nodes | Each delivery node: instance, network interface Afluem adds sending addresses to, and primary Elastic IP. |
| ecs\_cluster\_name | ECS cluster of the edge, track and jobs roles. |
| image | Image every role runs. |
| kms\_key\_arn | KMS key of the deployment; encrypt the secrets of secret\_environment with it. |
| load\_balancers | DNS name of the edge and track load balancers. |
| migrate\_image | Image the migration task runs. |
| migrate\_task | What runs afluem migrate as a one-off Fargate task before an upgrade: task definition, subnets and security group. docs/runbooks/upgrade.md uses it. |
| nat\_public\_ips | Addresses the edge, track and jobs roles egress from, for webhook receivers that filter by source. |
| public\_url | AFLUEM\_PUBLIC\_URL: the console, the API under /v1, MCP under /mcp and the docs under /docs. |
| reverse\_dns | Reverse DNS each delivery node's primary Elastic IP needs. |
| secret\_key\_secret\_name | Secrets Manager secret holding AFLUEM\_SECRET\_KEY; escrow it with docs/runbooks/secret-key.md. |
| service\_names | ECS service of each Fargate role. |
| track\_hostname | track.<hostname>: the name every customer tracking subdomain CNAMEs to, an alias of the track load balancer. |
<!-- END_TF_DOCS -->
