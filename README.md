<img alt="Afluem" src="https://raw.githubusercontent.com/afluem/design-system/main/packages/brand/assets/mark.svg" width="48" height="48">

# afluem-terraform

Run Afluem on AWS.

Terraform modules that deploy one complete Afluem instance: PostgreSQL,
the edge, track and jobs roles on ECS Fargate, the delivery nodes on EC2
with their own sending addresses, DNS, secrets, logs and alarms. One call
of `modules/afluem` is one deployment, so a control plane can create one
per customer.

## Architecture

```
                 internet
     |                 |                    |
  edge NLB          track NLB         delivery nodes (EC2, Elastic IPs)
  443 TLS, 80, 587  80, 443 TCP        25, 80, 443 in; 25 out to MX hosts
     |                 |                    |
  edge tasks        track tasks         afluem (host network)
  jobs tasks (no listener)                  |
     `------------- PostgreSQL 18 (RDS Multi-AZ) -------'
```

| Role | Runs on | Listens | Does |
|---|---|---|---|
| edge | Fargate, private subnets, N tasks | 8080 HTTP, 2587 SMTP submission | `/v1`, console, `/docs`, MCP, OAuth, submission; answers ACME HTTP-01 for the submission name |
| track | Fargate, private subnets, N tasks | 8081 HTTP, 8443 HTTPS | Open pixel and click redirects on customer tracking subdomains; answers their ACME HTTP-01 |
| jobs | Fargate, private subnets, N tasks | none | SES ingest, IP provisioning, DNS checks, webhooks, retention, the ACME orders of every certificate (stored in PostgreSQL for the other roles) |
| delivery | EC2, one per node, public subnets | 25, 80, 443 on the host | Delivers the queue to MX hosts from the node's sending addresses |

Every role serves `/healthz`, `/readyz` and `/metrics` on 9090, reached
only by load balancer health checks and the CloudWatch agent.

## Before the first apply

1. Ask AWS to unblock port 25 and raise the Elastic IP quota in the
   Region: [docs/runbooks/port-25-and-eip-quota.md](docs/runbooks/port-25-and-eip-quota.md).
2. Have a Route 53 hosted zone for the host names: `hostname`,
   `public_hostname`, `submission_hostname`, and `track.<hostname>`,
   which the module derives as Afluem does and every customer tracking
   subdomain CNAMEs to (output `track_hostname`).

## Use

```bash
cd environments/production
cp backend.hcl.example backend.hcl
cp terraform.tfvars.example terraform.tfvars
```

Set the state bucket in `backend.hcl` and the zone, host names, release
and digest in `terraform.tfvars`, then:

```bash
just terraform::init production
just plan production
```

Apply from CI or your own terminal after reviewing the plan; the
repository has no apply recipe. After the first apply:

- escrow `AFLUEM_SECRET_KEY`: [docs/runbooks/secret-key.md](docs/runbooks/secret-key.md);
- confirm the alarm email subscriptions;
- turn on `set_delivery_reverse_dns` once `hostname` resolves, and apply;
- add sending addresses: [docs/runbooks/ip-warm-up.md](docs/runbooks/ip-warm-up.md).

The jobs role migrates the database when it starts; upgrades run the
migrations first as a one-off task:
[docs/runbooks/upgrade.md](docs/runbooks/upgrade.md).

## Modules

| Module | Creates |
|---|---|
| [afluem](modules/afluem) | One deployment, wiring every module below |
| [network](modules/network) | VPC, subnets in 2+ zones, NAT for the private subnets, endpoints, flow logs |
| [secrets](modules/secrets) | KMS key, `AFLUEM_SECRET_KEY` and `AFLUEM_DATABASE_URL` secrets |
| [database](modules/database) | RDS PostgreSQL 18 Multi-AZ, PITR, Performance Insights |
| [service](modules/service) | One Fargate role with its Network Load Balancer and metrics sidecar |
| [delivery](modules/delivery) | Delivery nodes: instances, interfaces, Elastic IPs, systemd unit |
| [dns](modules/dns) | Route 53 records: host names, MX, MTA-STS, TLS-RPT, SPF |
| [observability](modules/observability) | Log groups, alarm topic, alarms |

Each module's README lists its inputs and outputs.

## Runbooks

- [Unblock port 25 and raise the Elastic IP quota](docs/runbooks/port-25-and-eip-quota.md)
- [Add and warm up a sending address](docs/runbooks/ip-warm-up.md)
- [Add a delivery node](docs/runbooks/add-delivery-node.md)
- [Upgrade Afluem](docs/runbooks/upgrade.md)
- [Restore PostgreSQL to a point in time](docs/runbooks/restore-from-pitr.md)
- [Escrow, recover or replace AFLUEM_SECRET_KEY](docs/runbooks/secret-key.md)

## Develop

```bash
just setup     # which tools are missing and how to install them
just check     # fmt, validate, tflint, checkov, trivy, module READMEs, afluem metric names, actionlint
just check-ci  # check plus the provider lock file, as CI runs it
just docs      # regenerate the module READMEs
```

`just check` needs no AWS credentials.

## License

Apache-2.0.
