# Add a delivery node

A delivery node is one EC2 instance with its own network interface and
primary Elastic IP. It delivers the messages whose source address is on
its interface, and answers on 25, 80 and 443 for `hostname`, whose A
record lists every node.

Blast radius: one new instance, interface, Elastic IP and the A records
of `hostname` and `mta-sts.<hostname>`; existing nodes are untouched.

## Before

- Elastic IP quota has room for the node and the sending addresses you
  will add to it: [port-25-and-eip-quota.md](port-25-and-eip-quota.md).
  Port 25 is per account and Region, so it is already open.
- Pick the zone: spread nodes over `availability_zone_index` 0, 1, ...

## Steps

1. Add the node to `delivery_nodes`. The key is its `AFLUEM_NODE_ID`,
   part of resource names: choose it once.

   ```hcl
   delivery_nodes = {
     node-a = { availability_zone_index = 0 }
     node-b = { availability_zone_index = 1 }
   }
   ```

2. Review the plan with `just plan production` and apply it from CI or
   your terminal. Expect: `aws_network_interface`, `aws_eip.primary`,
   `aws_instance`, the node's Prometheus parameter
   (`/afluem/<name>/delivery/nodes/<id>/prometheus`), the alarms of the
   node (status checks and `<name>-delivery-<id>-metrics-absent`, which
   stays in ALARM until the node reports), updated A records of
   `hostname` and `mta-sts.<hostname>`, an updated IP management policy
   on the app role, and, with `set_delivery_reverse_dns`, an
   `aws_eip_domain_name`. Nothing is replaced.
3. If the apply fails on `aws_eip_domain_name` because the A record does
   not resolve yet, wait for `dig +short <hostname>` to list the new
   address and apply again.
4. Check the node:

   ```bash
   aws ssm start-session --target <instance_id>
   sudo systemctl status afluem
   curl -fsS http://127.0.0.1:9090/readyz
   ```

5. In the console, add sending addresses on the new node and warm them
   up: [ip-warm-up.md](ip-warm-up.md).

## Remove a node

Sending addresses with reverse DNS stay in the account. Move them to
another node in Afluem before you remove the node from
`delivery_nodes`; set `deletion_protection = false` in
`terraform.tfvars` only for that apply, since it protects every node,
the database and the load balancers, and set it back to `true` after.
