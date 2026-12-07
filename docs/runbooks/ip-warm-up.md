# Add and warm up a sending address

Afluem owns sending addresses: Add IP on a pool assigns a secondary
private IP on a delivery node's interface, allocates an Elastic IP
tagged `afluem=sending` and associates them. Terraform ignores those
IPs on the interface (`ignore_changes` in `modules/delivery`) and never
sees the Elastic IP. The jobs role holds the IAM policy of the Afluem
Amazon EC2 guide, scoped to the delivery interfaces and to tagged
Elastic IPs.

## Before the first address

- Port 25 is open and the Elastic IP quota has room:
  [port-25-and-eip-quota.md](port-25-and-eip-quota.md).
- A Spamhaus Data Query Service key, so new addresses are checked
  against Spamhaus ZEN; Spamhaus answers no data to Amazon's resolvers.
  Store it in Secrets Manager, encrypted with the deployment key
  (output `kms_key_arn`), and pass it in `secret_environment`:

  ```hcl
  secret_environment = {
    AFLUEM_SPAMHAUS_DQS_KEY = "arn:aws:secretsmanager:us-east-1:111122223333:secret:afluem/afluem-prod/spamhaus-dqs-AbCdEf"
  }
  ```

## Add the address

1. In the console, IPs and pools, choose Add IP on the pool.
2. Afluem checks the address against the blocklists. A listed address
   waits; Replace releases it and allocates another. Replace works only
   before reverse DNS is set.
3. Publish the A record the address shows, such as
   `o3.mail.example.com -> 203.0.113.13`, in the hosted zone.
4. Afluem sets the reverse DNS and waits until DNS answers both ways.
5. Add the address to `spf_ip4` in the environment's variables and
   apply, so `_spf.<hostname>` lists it. Settings > Instance shows the
   whole record when it is missing one.

## Warm-up

Once the blocklist, reverse DNS and SPF steps pass, the address sends at
most `AFLUEM_WARMUP_SCHEDULE` messages per UTC day, one limit per day.
The default follows the generic Twilio SendGrid schedule, 50 on day 1 to
4,000,000 on day 17, then no limit. Change it for every role through
`environment`:

```hcl
environment = {
  AFLUEM_WARMUP_SCHEDULE = "50,100,500,1000,5000,10000,20000,40000,70000,100000"
}
```

While every address of a pool is at its daily limit, its mail waits in
the queue; the queue depth alarm fires when the backlog passes
`queue_depth_threshold`, and the queue age alarm when the oldest queued
message passes `queue_oldest_age_threshold_seconds` (24 h by default). Past `AFLUEM_SEND_GIVE_UP_AFTER` (72 h) a
message returns as expired.

## Watch

- Deferrals by provider in the console. A Gmail `4.7.28`, Yahoo
  `TSS04`, Outlook.com `4.7.650` or Orange `OFR_999` pauses that path on
  its own; repeated pauses on day N mean the schedule climbs too fast.
- Complaint and bounce rates per address.
- Pause an address with a reason to stop it while the pool sends from
  the others.

## Do not

- Release an address with reverse DNS: EC2 refuses it, and a warmed
  address cannot be recovered once released.
- Remove the `afluem=sending` tag: the jobs role loses access and the
  reconciler reports the address as gone.
