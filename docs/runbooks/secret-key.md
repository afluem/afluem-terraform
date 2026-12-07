# Escrow, recover or replace AFLUEM_SECRET_KEY

`AFLUEM_SECRET_KEY` seals every domain's DKIM private key and the ACME
certificates in PostgreSQL. A database backup without the key cannot
sign mail. Losing it means generating a new DKIM key, and publishing a
new DKIM record, for every sending domain.

The secrets module generates the key once (32 random bytes, base64)
through an ephemeral resource and a write-only argument: it is never in
the plan or the state, and Terraform never writes it again. The secret
is `afluem/<name>/secret-key`, encrypted with the deployment's KMS key,
recoverable for 30 days after deletion. The secret carries
`prevent_destroy`, so no plan can delete it; removing a deployment on
purpose means escrowing the key and removing that lifecycle line first.

## Escrow, right after the first apply

Two people, one session, no shell history:

```bash
set +o history
aws secretsmanager get-secret-value --secret-id afluem/afluem-prod/secret-key \
  --query SecretString --output text
set -o history
```

- Store the value in the team's password manager, in a vault entry
  separate from database credentials, and in an offline copy (printed,
  in the safe). Never in the repository, a ticket or chat.
- Record the SHA-256 next to the entry, to check it later without
  revealing it:

  ```bash
  aws secretsmanager get-secret-value --secret-id afluem/afluem-prod/secret-key \
    --query SecretString --output text | tr -d '\n' | shasum -a 256
  ```

- Set `secret_replica_regions` to one other Region, so a regional outage
  of Secrets Manager does not take the key with it.

Check the escrow every quarter: the SHA-256 of the escrowed value equals
the one above.

## Recover a deleted secret

Within the recovery window:

```bash
aws secretsmanager restore-secret --secret-id afluem/afluem-prod/secret-key
```

## Restore the key from escrow

When the secret is gone past its window, or a new deployment must read
an existing database (disaster recovery into another account or
Region):

1. Apply the deployment so the secret exists.
2. Write the escrowed value as the current version:

   ```bash
   set +o history
   read -rs KEY
   aws secretsmanager put-secret-value --secret-id afluem/afluem-prod/secret-key --secret-string "$KEY"
   unset KEY
   set -o history
   ```

   Terraform leaves this version alone: the write-only version number
   does not change and `version_stages` is ignored.
3. Restart every role so it reads the key:

   ```bash
   for role in edge track jobs; do
     aws ecs update-service --cluster afluem-prod --service "afluem-prod-$role" --force-new-deployment >/dev/null
   done
   aws ssm send-command --document-name AWS-RunShellScript \
     --instance-ids i-0123456789abcdef0 --parameters 'commands=["systemctl restart afluem"]'
   ```

4. Verify: a test send from a domain added before the loss is signed
   (its DKIM result is pass at the receiver).

## Replace the key

`AFLUEM_SECRET_KEY` takes a comma-separated keyring: the first key
seals and signs, every key listed opens what it sealed and verifies the
tracking links it signed, and the jobs role seals every stored value
again under the first key (Afluem architecture, "Rotating the secret
key"). To rotate:

1. Generate a key and write the ring, new key first, as the current
   version of the secret:

   ```bash
   set +o history
   NEW=$(openssl rand -base64 32)
   OLD=$(aws secretsmanager get-secret-value --secret-id afluem/afluem-prod/secret-key \
     --query SecretString --output text)
   aws secretsmanager put-secret-value --secret-id afluem/afluem-prod/secret-key \
     --secret-string "$NEW,$OLD"
   unset NEW OLD
   set -o history
   ```

2. Escrow the new key as in "Escrow, right after the first apply", next
   to the old one.
3. Restart every role, together, as in step 3 of "Restore the key from
   escrow". A process still on the old ring cannot open a value sealed
   under the new key.
4. Watch the jobs logs: each hourly pass logs
   `secrets sealed again under the current key` with a count until no
   value sealed under the old key is left. A value that no key opens
   logs `a stored secret opens with no key of AFLUEM_SECRET_KEY`.
5. Keep the old key in the ring while mail with tracked links it signed
   can still be clicked: removing it turns those links into 404. Then
   write the new key alone as the current version, restart the roles,
   and retire the old escrow entry.

If the key leaks, a copy of the database together with it reveals the
DKIM private keys: rotate as above, then rotate each sending domain's
DKIM key in Afluem, since the old key still opens a backup taken
before the rotation.
