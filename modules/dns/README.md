# dns

Route 53 records of a deployment:

| Record | Points to |
|---|---|
| `public_hostname` A (alias) | edge load balancer |
| `submission_hostname` A (alias) | edge load balancer |
| `track_hostname` A (alias), `track.<hostname>` from the afluem module | track load balancer |
| `hostname` A | primary Elastic IP of every delivery node |
| `hostname` MX | `10 hostname` (DMARC, TLS-RPT, feedback loops) |
| `mta-sts.hostname` A | delivery nodes |
| `_smtp._tls.hostname` TXT | `v=TLSRPTv1; rua=mailto:tlsrpt@hostname` |
| `_mta-sts.hostname` TXT | when `mta_sts_policy_id` is set |
| `_spf.hostname` TXT | when `spf_ip4` is set |

Sending addresses and their `o<n>.hostname` names belong to Afluem,
which shows the records to publish. `set_delivery_reverse_dns` sets the
reverse DNS of the primary Elastic IPs once the A record resolves.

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
| [aws_eip_domain_name.delivery](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/eip_domain_name) | resource |
| [aws_route53_record.alias](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/route53_record) | resource |
| [aws_route53_record.hostname](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/route53_record) | resource |
| [aws_route53_record.mta_sts](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/route53_record) | resource |
| [aws_route53_record.mta_sts_policy_id](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/route53_record) | resource |
| [aws_route53_record.mx](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/route53_record) | resource |
| [aws_route53_record.spf](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/route53_record) | resource |
| [aws_route53_record.tls_rpt](https://registry.terraform.io/providers/hashicorp/aws/6.73.0/docs/resources/route53_record) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| delivery\_public\_ips | Primary Elastic IP of each delivery node, keyed by node ID. | `map(string)` | n/a | yes |
| edge\_load\_balancer | DNS name and hosted zone ID of the edge load balancer. | ```object({ dns_name = string zone_id = string })``` | n/a | yes |
| hostname | AFLUEM\_HOSTNAME, such as mail.example.com: HELO name, MX of DMARC, TLS-RPT and bounce mail, parent of the o<n> names of sending addresses. Its A records are the delivery nodes. | `string` | n/a | yes |
| public\_hostname | Host name of the console, the API and MCP (AFLUEM\_PUBLIC\_URL), such as afluem.example.com; an alias of the edge load balancer. | `string` | n/a | yes |
| submission\_hostname | AFLUEM\_SUBMISSION\_HOSTNAME, the SMTP submission name clients connect to on port 587, such as smtp.example.com; an alias of the edge load balancer. | `string` | n/a | yes |
| track\_hostname | Host name every customer tracking subdomain CNAMEs to, such as track.mail.example.com; an alias of the track load balancer. | `string` | n/a | yes |
| track\_load\_balancer | DNS name and hosted zone ID of the track load balancer. | ```object({ dns_name = string zone_id = string })``` | n/a | yes |
| zone\_id | Route 53 hosted zone that holds every name below. | `string` | n/a | yes |
| delivery\_allocation\_ids | Allocation ID of each delivery node's primary Elastic IP, keyed by node ID. | `map(string)` | `{}` | no |
| mta\_sts\_policy\_id | id of the \_mta-sts.<hostname> record, as Afluem shows it for its inbound policy. Null leaves the record out. | `string` | `null` | no |
| set\_delivery\_reverse\_dns | Set the reverse DNS of each delivery node's primary Elastic IP to hostname. Turn on after the A record of hostname resolves; Amazon EC2 refuses it before. | `bool` | `false` | no |
| spf\_ip4 | Every sending address of the instance, copied from Settings > Instance, published as the \_spf.<hostname> record that each sending domain includes. Empty leaves the record to you. | `list(string)` | `[]` | no |
| ttl | TTL in seconds of the records that are not aliases. | `number` | `300` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| public\_url | AFLUEM\_PUBLIC\_URL. |
| reverse\_dns | Reverse DNS each delivery node's primary Elastic IP needs, keyed by node ID. Sending addresses get o<n> names from Afluem itself. |
<!-- END_TF_DOCS -->
