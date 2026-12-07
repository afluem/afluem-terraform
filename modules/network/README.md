# network

VPC with public, private and database subnets in at least two
Availability Zones, NAT gateways for the private subnets only, S3 and
DynamoDB gateway endpoints, optional interface endpoints, a default
security group with no rules, and flow logs of rejected traffic.

Delivery nodes and load balancers use the public subnets; the edge,
track and jobs tasks use the private subnets; PostgreSQL uses the
database subnets, which have no route to the internet. The subnet
outputs wait for the routes and route table associations, so nothing
starts in a subnet before it can reach the internet.

Interface endpoints trade an hourly charge per endpoint and zone for
the NAT per-GB processing charge of that service's traffic. The images
come from `ghcr.io` and `public.ecr.aws`, which private ECR endpoints do
not serve, and STS and EC2 calls (provider connections, IP management)
move kilobytes per call; at the documented scale none of `ecr.api`,
`ecr.dkr`, `sts` or `ec2` reaches the break-even traffic of
`hourly price x 730 h x az_count / NAT price per GB`, so the default
keeps `logs` and `secretsmanager` only. `nat_gateway_per_az = false`
saves one NAT gateway per extra zone at the cost of private egress when
the NAT zone fails.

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
| [aws_cloudwatch_log_group.flow_logs](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/cloudwatch_log_group) | resource |
| [aws_default_security_group.this](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/default_security_group) | resource |
| [aws_eip.nat](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/eip) | resource |
| [aws_flow_log.this](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/flow_log) | resource |
| [aws_iam_role.flow_logs](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/iam_role) | resource |
| [aws_iam_role_policy.flow_logs](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/iam_role_policy) | resource |
| [aws_internet_gateway.this](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/internet_gateway) | resource |
| [aws_nat_gateway.this](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/nat_gateway) | resource |
| [aws_route.private_nat](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/route) | resource |
| [aws_route.public_internet](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/route) | resource |
| [aws_route_table.database](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/route_table) | resource |
| [aws_route_table.private](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/route_table) | resource |
| [aws_route_table.public](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/route_table) | resource |
| [aws_route_table_association.database](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/route_table_association) | resource |
| [aws_route_table_association.private](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/route_table_association) | resource |
| [aws_route_table_association.public](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/route_table_association) | resource |
| [aws_security_group.endpoints](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/security_group) | resource |
| [aws_subnet.database](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/subnet) | resource |
| [aws_subnet.private](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/subnet) | resource |
| [aws_subnet.public](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/subnet) | resource |
| [aws_vpc.this](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/vpc) | resource |
| [aws_vpc_endpoint.gateway](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/vpc_endpoint) | resource |
| [aws_vpc_endpoint.interface](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/vpc_endpoint) | resource |
| [aws_vpc_security_group_ingress_rule.endpoints_https](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/vpc_security_group_ingress_rule) | resource |
| [aws_availability_zones.available](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/data-sources/availability_zones) | data source |
| [aws_iam_policy_document.flow_logs](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.flow_logs_assume](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/data-sources/iam_policy_document) | data source |
| [aws_region.current](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/data-sources/region) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| kms\_key\_arn | ARN of the KMS key that encrypts the flow log group. | `string` | n/a | yes |
| name | Name of the Afluem deployment, used as the prefix of every resource name. | `string` | n/a | yes |
| az\_count | Number of Availability Zones the subnets span. At least 2, so the database can run Multi-AZ. | `number` | `2` | no |
| cidr\_block | IPv4 CIDR block of the VPC. The module carves /24 subnets from it, so use a /16. | `string` | `"10.40.0.0/16"` | no |
| flow\_log\_retention\_days | Days the VPC flow log group keeps rejected-traffic records. | `number` | `365` | no |
| interface\_endpoints | AWS services reached through interface VPC endpoints instead of NAT, such as logs and secretsmanager. Each endpoint costs per hour and Availability Zone; add one when its NAT traffic costs more. | `set(string)` | ```[ "logs", "secretsmanager" ]``` | no |
| nat\_gateway\_per\_az | One NAT gateway per Availability Zone (true) or a single shared one (false, cheaper, loses egress of the private subnets when its zone fails). Only the edge, track and jobs tasks egress through NAT; delivery nodes use their own Elastic IPs. | `bool` | `true` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| availability\_zones | Availability Zones the subnets span, in subnet order. |
| database\_subnet\_ids | IDs of the database subnets, which have no route to the internet. |
| nat\_public\_ips | Public IPv4 addresses the private subnets egress from; allow-list them where a webhook receiver filters by source address. |
| private\_subnet\_ids | IDs of the private subnets, one per Availability Zone, in availability\_zones order. The edge, track and jobs tasks live here. |
| public\_subnet\_ids | IDs of the public subnets, one per Availability Zone, in availability\_zones order. Load balancers and delivery nodes live here. |
| vpc\_cidr\_block | IPv4 CIDR block of the VPC. |
| vpc\_id | ID of the VPC. |
<!-- END_TF_DOCS -->
