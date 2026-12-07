# delivery

The delivery nodes: one EC2 instance per node on Amazon Linux 2023, with

- its own network interface, whose secondary private IPs Afluem manages
  (Terraform ignores them), and a primary Elastic IP for inbound mail,
  ACME and MTA-STS;
- IMDSv2 with a hop limit of 2, as the Afluem Amazon EC2 guide
  (`docs/self-hosting/amazon-ec2`) requires when Afluem runs in a
  container on the instance;
- a security group with 25, 80 and 443 in, and 25, 80, 443 and
  PostgreSQL out;
- a systemd unit, `afluem.service`, that runs the container with
  `--network host`;
- the CloudWatch agent, which scrapes `/metrics` on 127.0.0.1:9090 and
  sends memory and disk metrics.

User data only bootstraps the node: it installs `docker` and
`amazon-cloudwatch-agent` (with retries), writes `/etc/afluem/node.conf`
and `/usr/local/libexec/afluem-sync`, and starts the service. Terraform
ignores later changes to user data and to the AMI, so an apply never
stops a node. Everything else lives in SSM parameters under
`/afluem/<name>/delivery/`: `image`, `environment`, `secrets`, `unit`,
`cloudwatch-agent` and `nodes/<id>/prometheus`. `afluem-sync` runs
before every start of `afluem.service`: it reads them, retries each AWS
call and the image pull with bounded backoff, restarts the CloudWatch
agent when its configuration changed, and installs a changed unit. A
changed unit applies after
`afluem-sync --reload && systemctl restart afluem`
([upgrade runbook](../../docs/runbooks/upgrade.md)).

The packages are not pinned to versions. Amazon Linux 2023 locks its
repositories to the release of the AMI, so the AMI the node booted from
fixes the package set; pin `ami_ssm_parameter` to an AMI release to pin
them. A changed user data template reaches only new or replaced nodes.

`ip_management_policy_json` is the IAM policy of the Afluem Amazon EC2
guide, scoped to these interfaces and to Elastic IPs tagged
`afluem=sending`; the afluem module attaches it to the role that runs
the jobs loops.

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
| [aws_eip.primary](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/eip) | resource |
| [aws_iam_instance_profile.this](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/iam_instance_profile) | resource |
| [aws_iam_role.this](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/iam_role) | resource |
| [aws_iam_role_policy.node](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/iam_role_policy) | resource |
| [aws_iam_role_policy_attachment.ssm](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/iam_role_policy_attachment) | resource |
| [aws_instance.this](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/instance) | resource |
| [aws_network_interface.this](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/network_interface) | resource |
| [aws_security_group.this](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/security_group) | resource |
| [aws_ssm_parameter.cloudwatch_agent](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/ssm_parameter) | resource |
| [aws_ssm_parameter.environment](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/ssm_parameter) | resource |
| [aws_ssm_parameter.image](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/ssm_parameter) | resource |
| [aws_ssm_parameter.prometheus](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/ssm_parameter) | resource |
| [aws_ssm_parameter.secrets](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/ssm_parameter) | resource |
| [aws_ssm_parameter.unit](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/ssm_parameter) | resource |
| [aws_vpc_security_group_egress_rule.database](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/vpc_security_group_egress_rule) | resource |
| [aws_vpc_security_group_egress_rule.internet](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/vpc_security_group_egress_rule) | resource |
| [aws_vpc_security_group_ingress_rule.public](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/vpc_security_group_ingress_rule) | resource |
| [aws_caller_identity.current](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/data-sources/caller_identity) | data source |
| [aws_iam_policy_document.assume](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.ip_management](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.node](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/data-sources/iam_policy_document) | data source |
| [aws_partition.current](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/data-sources/partition) | data source |
| [aws_region.current](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/data-sources/region) | data source |
| [aws_ssm_parameter.ami](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/data-sources/ssm_parameter) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| database\_security\_group\_id | Security group of the database the nodes connect to. | `string` | n/a | yes |
| image | Container image of Afluem, by tag and digest. Changing it updates an SSM parameter; nodes pick it up on restart (docs/runbooks/upgrade.md). | `string` | n/a | yes |
| kms\_key\_arn | ARN of the KMS key that encrypts the secrets and the root volume. | `string` | n/a | yes |
| log\_group\_name | CloudWatch log group of the container. | `string` | n/a | yes |
| metrics | CloudWatch agent settings: the log group and namespace of the scraped Prometheus metrics, their declarations, and the namespace of host metrics. | ```object({ log_group_name = string namespace = string host_namespace = string declarations = list(object({ source_labels = list(string) label_matcher = string dimensions = list(list(string)) metric_selectors = list(string) })) })``` | n/a | yes |
| name | Name of the Afluem deployment, used as the prefix of every resource name. | `string` | n/a | yes |
| nodes | Delivery nodes keyed by node ID (AFLUEM\_NODE\_ID), each in a public subnet. The ID is part of resource names and must stay stable: renaming a node replaces its instance, interface and primary Elastic IP. | ```map(object({ subnet_id = string instance_type = optional(string) }))``` | n/a | yes |
| secrets | Environment variables read from Secrets Manager when the service starts, name to secret ARN. | `map(string)` | n/a | yes |
| vpc\_id | ID of the VPC. | `string` | n/a | yes |
| admin\_port | Port of the admin listener on the loopback interface, scraped by the CloudWatch agent. | `number` | `9090` | no |
| ami\_ssm\_parameter | Public SSM parameter that names the Amazon Linux 2023 AMI; its architecture must match instance\_type. Terraform ignores later AMI changes; the upgrade runbook replaces a node on purpose. | `string` | `"/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64"` | no |
| environment | Plain environment of the container. The module sets AFLUEM\_MODES, AFLUEM\_ADMIN\_ADDR (loopback) and AFLUEM\_NODE\_ID. | `map(string)` | `{}` | no |
| instance\_type | EC2 instance type of a node that sets none. Its IPv4 addresses per interface cap the sending addresses of the node. | `string` | `"m7g.large"` | no |
| root\_volume\_size | Root volume size in GiB. | `number` | `30` | no |
| stop\_timeout\_seconds | Seconds the container gets to finish sessions after SIGTERM. | `number` | `45` | no |
| termination\_protection | Refuse to terminate a node through the API. | `bool` | `true` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| image\_parameter\_name | SSM parameter holding the image the nodes run. |
| instance\_ids | Instance ID of each node, keyed by node ID. |
| ip\_management\_policy\_json | IAM policy that lets the role running IP provisioning add sending addresses to these nodes, as docs/self-hosting/amazon-ec2 of Afluem scopes it. |
| network\_interface\_ids | Primary network interface of each node, keyed by node ID; Afluem adds the node's sending addresses to it. |
| primary\_allocation\_ids | Allocation ID of each node's primary Elastic IP, keyed by node ID, for its reverse DNS. |
| primary\_public\_ips | Primary Elastic IP of each node, keyed by node ID; the A records of the instance host name and mta-sts point to them. |
| role\_name | IAM role of the delivery nodes. |
| security\_group\_id | Security group of the delivery nodes. |
<!-- END_TF_DOCS -->
