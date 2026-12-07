# observability

Log groups `/afluem/<name>/<role>`, the embedded-metric-format log group
of the scraped Prometheus metrics, an encrypted SNS topic with optional
email subscriptions, and alarms:

- PostgreSQL CPU, free storage and freeable memory;
- unhealthy and missing healthy targets of each load balancer target group;
- instance and system status of each delivery node, with EC2 recovery on
  a system failure;
- `afluem_queue_messages{state="queued"}`, an estimate from PostgreSQL
  statistics rather than a count, above `queue_depth_threshold` and
  `afluem_queue_oldest_age_seconds{state="queued"}` above
  `queue_oldest_age_threshold_seconds`; both treat missing data as not
  breaching, and a separate alarm fires when the jobs role reports no
  queue metric for 10 minutes;
- no `afluem_database_max_connections`, which every process reports
  once its database pool is open, for 10 minutes from each Fargate role
  (`ecs_services`) and from each delivery node
  (`delivery_instance_ids`), so a node that never finishes its first
  boot raises its own alarm;
- with `running_task_alarms`, the Container Insights metric
  `RunningTaskCount` of each service below its `min_capacity` for 5
  minutes.

`metric_declarations` turns the scraped Prometheus metrics into
CloudWatch metrics: `afluem_database_max_connections` by `deployment`
and `role`, and by `deployment`, `role` and `node` for delivery, and the
queue gauges of the jobs role by `deployment` and `state`.

Every `afluem_*` name in this module's `.tf` files must be listed in
`afluem-metrics.txt`, the output of `afluem metrics names` at the
release the deployment runs; `just check` fails otherwise. Refresh the
file with each upgrade (`docs/runbooks/upgrade.md`).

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
| [aws_cloudwatch_log_group.metrics](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/cloudwatch_log_group) | resource |
| [aws_cloudwatch_log_group.role](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/cloudwatch_log_group) | resource |
| [aws_cloudwatch_metric_alarm.instance_status](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/cloudwatch_metric_alarm) | resource |
| [aws_cloudwatch_metric_alarm.node_metrics_absent](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/cloudwatch_metric_alarm) | resource |
| [aws_cloudwatch_metric_alarm.queue_depth](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/cloudwatch_metric_alarm) | resource |
| [aws_cloudwatch_metric_alarm.queue_metrics_absent](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/cloudwatch_metric_alarm) | resource |
| [aws_cloudwatch_metric_alarm.queue_oldest_age](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/cloudwatch_metric_alarm) | resource |
| [aws_cloudwatch_metric_alarm.rds_cpu](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/cloudwatch_metric_alarm) | resource |
| [aws_cloudwatch_metric_alarm.rds_memory](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/cloudwatch_metric_alarm) | resource |
| [aws_cloudwatch_metric_alarm.rds_storage](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/cloudwatch_metric_alarm) | resource |
| [aws_cloudwatch_metric_alarm.role_metrics_absent](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/cloudwatch_metric_alarm) | resource |
| [aws_cloudwatch_metric_alarm.running_tasks](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/cloudwatch_metric_alarm) | resource |
| [aws_cloudwatch_metric_alarm.system_status](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/cloudwatch_metric_alarm) | resource |
| [aws_cloudwatch_metric_alarm.target_none_healthy](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/cloudwatch_metric_alarm) | resource |
| [aws_cloudwatch_metric_alarm.target_unhealthy](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/cloudwatch_metric_alarm) | resource |
| [aws_sns_topic.alarms](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/sns_topic) | resource |
| [aws_sns_topic_subscription.email](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/sns_topic_subscription) | resource |
| [aws_partition.current](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/data-sources/partition) | data source |
| [aws_region.current](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/data-sources/region) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| database\_identifier | RDS instance identifier. | `string` | n/a | yes |
| kms\_key\_arn | ARN of the KMS key that encrypts the log groups and the alarm topic. | `string` | n/a | yes |
| name | Name of the Afluem deployment, used as the prefix of every resource name. | `string` | n/a | yes |
| alarm\_emails | Email addresses subscribed to the alarm topic; each confirms its subscription by email. | `set(string)` | `[]` | no |
| database\_cpu\_threshold | PostgreSQL CPU percent that raises the alarm. | `number` | `80` | no |
| database\_free\_storage\_gib | Free storage in GiB under which the alarm fires. | `number` | `10` | no |
| database\_freeable\_memory\_mib | Freeable memory in MiB under which the alarm fires. | `number` | `256` | no |
| delivery\_instance\_ids | Instance ID of each delivery node, keyed by node ID. | `map(string)` | `{}` | no |
| ecs\_cluster\_name | ECS cluster of the Fargate roles, for the RunningTaskCount alarms. | `string` | `null` | no |
| ecs\_services | Fargate services keyed by role, each with its ECS service name and min\_capacity: one metrics absence alarm per role and, with running\_task\_alarms, one RunningTaskCount alarm. | ```map(object({ service_name = string min_capacity = number }))``` | `{}` | no |
| log\_retention\_days | Days the role log groups keep events. | `number` | `365` | no |
| metrics\_log\_retention\_days | Days the embedded-metric-format log group keeps the raw scrapes; the metrics themselves stay in CloudWatch. | `number` | `365` | no |
| metrics\_namespace | CloudWatch namespace of the Prometheus metrics scraped from the admin listeners. | `string` | `"Afluem"` | no |
| queue\_depth\_threshold | Queued messages above which the queue depth alarm fires. | `number` | `50000` | no |
| queue\_oldest\_age\_threshold\_seconds | Age in seconds of the oldest queued message above which the queue age alarm fires; Afluem returns a message as expired after AFLUEM\_SEND\_GIVE\_UP\_AFTER (72 h by default). | `number` | `86400` | no |
| roles | Roles that get a log group /afluem/<name>/<role>. | `list(string)` | ```[ "edge", "track", "jobs", "delivery" ]``` | no |
| running\_task\_alarms | Alarm on the Container Insights metric RunningTaskCount of each service in ecs\_services. Needs Container Insights on the cluster; without it the metric is missing and the alarms fire. | `bool` | `true` | no |
| target\_groups | Load balancer target groups to watch, keyed by a static label such as edge-8080, each with the ARN suffixes of its load balancer and target group. | ```map(object({ load_balancer = string target_group = string }))``` | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| alarm\_topic\_arn | SNS topic every alarm notifies. |
| log\_group\_names | Log group of each role, keyed by role. |
| metric\_declarations | Embedded metric format declarations the CloudWatch agents apply: which Prometheus metrics become CloudWatch metrics, and their dimensions. |
| metrics\_log\_group\_name | Log group the CloudWatch agents write embedded-metric-format scrapes to. |
| metrics\_namespace | CloudWatch namespace of the scraped Prometheus metrics. |
<!-- END_TF_DOCS -->
