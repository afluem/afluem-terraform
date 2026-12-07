# Unblock port 25 and raise the Elastic IP quota

Do both before the first production apply, in the account and Region of
the deployment. Each takes up to two days.

## Why

- Amazon EC2 throttles outbound port 25 on every new account. Until AWS
  lifts it, delivery nodes time out on every MX host and mail waits in
  the queue until `AFLUEM_SEND_GIVE_UP_AFTER`.
- An account starts with 5 Elastic IPs per Region. A deployment uses one
  per NAT gateway, one per delivery node, and one per sending address.

## Count the Elastic IPs you need

```
NAT gateways (az_count, or 1 with nat_gateway_per_az = false)
+ delivery nodes
+ sending addresses you plan for the next year
+ 2 spare for Replace
```

Two zones, two nodes and four sending addresses need 10.

Each sending address is a secondary private IP on its node's interface,
so the instance type caps it. Read the cap before you choose
`delivery_instance_type`:

```bash
aws ec2 describe-instance-types --instance-types m7g.large \
  --query 'InstanceTypes[].NetworkInfo.Ipv4AddressesPerInterface'
```

## Raise the Elastic IP quota

1. Find the quota code; do not copy one from elsewhere:

   ```bash
   aws service-quotas list-service-quotas --service-code ec2 \
     --query "Quotas[?QuotaName=='EC2-VPC Elastic IPs'].[QuotaCode,Value]" --output text
   ```

2. Request the count from above:

   ```bash
   aws service-quotas request-service-quota-increase --service-code ec2 \
     --quota-code <code from step 1> --desired-value 10
   ```

3. Track it with `aws service-quotas list-requested-service-quota-change-history --service-code ec2`.

## Unblock port 25

1. Open the email sending limit request linked from
   <https://repost.aws/knowledge-center/ec2-port-25-throttle> while
   signed in to the deployment's account.
2. Name the Region, describe the use (transactional and marketing mail
   of your own customers, with bounce and complaint handling), and list
   the reverse DNS you will use: `hostname` for each node's primary
   Elastic IP, and `o<n>.<hostname>` for sending addresses.
3. AWS answers by email. The approval covers the account and Region.

## Verify

After the first apply, open a shell on a node with Session Manager
(`aws ssm start-session --target <instance_id>`, the IDs are in
`just terraform::output production delivery_nodes`) and run:

```bash
timeout 5 bash -c '</dev/tcp/gmail-smtp-in.l.google.com/25' && echo "port 25 open"
```

A timeout means the throttle is still on: check the request's status
before you look elsewhere.

## Then

- Turn on `set_delivery_reverse_dns` once `dig +short <hostname>` returns
  the nodes' primary Elastic IPs, and apply.
- Add sending addresses in the console and warm them up:
  [ip-warm-up.md](ip-warm-up.md).
