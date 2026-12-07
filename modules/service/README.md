# service

One Afluem role (edge, track or jobs) on ECS Fargate: task definition,
service with a deployment circuit breaker, CPU target tracking between
`min_capacity` and `max_capacity`, and, when `listeners` is not empty, a
public Network Load Balancer with client IP preservation whose target
groups check `/readyz` on the admin port.

A CloudWatch agent sidecar scrapes `/metrics` on the admin port and
publishes the declared Prometheus metrics in embedded metric format.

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

## Resources

| Name | Type |
| ---- | ---- |
| [aws_appautoscaling_policy.cpu](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/appautoscaling_policy) | resource |
| [aws_appautoscaling_target.this](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/appautoscaling_target) | resource |
| [aws_ecs_service.this](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/ecs_service) | resource |
| [aws_ecs_task_definition.this](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/ecs_task_definition) | resource |
| [aws_iam_role.execution](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/iam_role) | resource |
| [aws_iam_role.task](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/iam_role) | resource |
| [aws_iam_role_policy.execution](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/iam_role_policy) | resource |
| [aws_iam_role_policy.metrics](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/iam_role_policy) | resource |
| [aws_lb.this](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/lb) | resource |
| [aws_lb_listener.this](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/lb_listener) | resource |
| [aws_lb_target_group.this](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/lb_target_group) | resource |
| [aws_security_group.nlb](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/security_group) | resource |
| [aws_security_group.task](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/security_group) | resource |
| [aws_vpc_security_group_egress_rule.nlb_to_task](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/vpc_security_group_egress_rule) | resource |
| [aws_vpc_security_group_egress_rule.task_database](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/vpc_security_group_egress_rule) | resource |
| [aws_vpc_security_group_egress_rule.task_tcp](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/vpc_security_group_egress_rule) | resource |
| [aws_vpc_security_group_ingress_rule.nlb_listener](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/vpc_security_group_ingress_rule) | resource |
| [aws_vpc_security_group_ingress_rule.task_from_nlb](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/vpc_security_group_ingress_rule) | resource |
| [aws_caller_identity.current](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/data-sources/caller_identity) | data source |
| [aws_iam_policy_document.execution](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.metrics](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.tasks_assume](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_role.task](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/data-sources/iam_role) | data source |
| [aws_partition.current](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/data-sources/partition) | data source |
| [aws_region.current](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/data-sources/region) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| cluster\_arn | ARN of the ECS cluster. | `string` | n/a | yes |
| cluster\_name | Name of the ECS cluster, for the autoscaling target. | `string` | n/a | yes |
| database\_security\_group\_id | Security group of the database the tasks connect to. | `string` | n/a | yes |
| image | Container image of Afluem, by tag and digest, such as ghcr.io/afluem/afluem:v0.1.0@sha256:... | `string` | n/a | yes |
| kms\_key\_arn | ARN of the KMS key that encrypts the injected secrets. | `string` | n/a | yes |
| log\_group\_name | CloudWatch log group of the containers. | `string` | n/a | yes |
| metrics | Prometheus scrape of the admin listener by the CloudWatch agent sidecar: its image, the log group of the embedded metric format, the namespace and the metric declarations. | ```object({ agent_image = string log_group_name = string namespace = string declarations = list(object({ source_labels = list(string) label_matcher = string dimensions = list(list(string)) metric_selectors = list(string) })) })``` | n/a | yes |
| name | Name of the Afluem deployment, used as the prefix of every resource name. | `string` | n/a | yes |
| role | Afluem role the service runs, set as AFLUEM\_MODES: edge, track or jobs. Delivery runs on EC2 through the delivery module. | `string` | n/a | yes |
| subnet\_ids | Private subnet IDs the tasks run in, in at least two Availability Zones. | `list(string)` | n/a | yes |
| vpc\_id | ID of the VPC. | `string` | n/a | yes |
| access\_logs\_bucket | S3 bucket for the load balancer's access logs; null keeps them off. | `string` | `null` | no |
| admin\_port | Port of the admin listener (/healthz, /readyz, /metrics), set as AFLUEM\_ADMIN\_ADDR. Only the load balancer health checks and the metrics sidecar reach it. | `number` | `9090` | no |
| certificate\_arn | ACM certificate of the TLS listeners. | `string` | `null` | no |
| cpu | Fargate task CPU units. | `number` | `512` | no |
| cpu\_architecture | ARM64 (Graviton) or X86\_64; the Afluem image ships both. | `string` | `"ARM64"` | no |
| cpu\_target\_percent | Average CPU utilization the service scales to keep. | `number` | `60` | no |
| deletion\_protection | Refuse to delete the load balancer. | `bool` | `true` | no |
| egress\_tcp\_ports | TCP ports the tasks may open to the internet. 443 reaches AWS APIs, ACME and HTTPS webhooks. | `list(number)` | ```[ 443 ]``` | no |
| environment | Plain environment variables of the container. The module sets AFLUEM\_MODES and AFLUEM\_ADMIN\_ADDR. | `map(string)` | `{}` | no |
| listeners | Public listeners of the role's Network Load Balancer: the port clients connect to, TCP or TLS (TLS ends at the load balancer with certificate\_arn), and the container port it forwards to. Empty creates no load balancer. | ```list(object({ port = number protocol = string target_port = number }))``` | `[]` | no |
| max\_capacity | Most tasks the CPU target may scale out to. | `number` | `6` | no |
| memory | Fargate task memory in MiB. | `number` | `1024` | no |
| min\_capacity | Fewest tasks; also the count the service starts with. | `number` | `2` | no |
| public\_subnet\_ids | Public subnet IDs of the Network Load Balancer. Ignored when listeners is empty. | `list(string)` | `[]` | no |
| secrets | Environment variables injected from Secrets Manager, name to secret ARN. | `map(string)` | `{}` | no |
| ssl\_policy | Security policy of the TLS listeners. | `string` | `"ELBSecurityPolicy-TLS13-1-2-2021-06"` | no |
| stop\_timeout\_seconds | Seconds a container gets to drain after SIGTERM before SIGKILL, at most 120 on Fargate. | `number` | `45` | no |
| task\_role\_name | Name of an existing IAM role the tasks run as, when several roles share one AWS identity. Null creates a role for this service. | `string` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| execution\_role\_arn | ARN of the task execution role. |
| load\_balancer | The role's Network Load Balancer: ARN suffix, DNS name and hosted zone ID; null without listeners. |
| security\_group\_id | Security group of the tasks. |
| service\_name | Name of the ECS service. |
| target\_group\_arn\_suffixes | ARN suffix of each target group, keyed by container port. |
| task\_definition\_arn | ARN of the task definition revision the service runs. |
| task\_role\_name | Name of the IAM role the tasks run as. |
<!-- END_TF_DOCS -->
