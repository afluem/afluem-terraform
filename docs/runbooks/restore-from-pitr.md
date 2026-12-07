# Restore PostgreSQL to a point in time

Restores the database of a deployment to a time inside its backup
window (`backup_retention_days`, 14 by default) and swaps the restored
instance in under the original identifier, so the endpoint, and with it
`AFLUEM_DATABASE_URL`, stays the same.

Blast radius: every role of the deployment stops for the whole
procedure; mail accepted after the restore time is lost from the
database. Messages already handed to MX hosts stay sent.

## Values

```bash
export AWS_REGION=us-east-1
NAME=afluem-prod
CLUSTER=$NAME
RESTORE_TIME=2026-12-06T10:15:00Z
```

Check the time is restorable:

```bash
aws rds describe-db-instance-automated-backups --db-instance-identifier "$NAME" \
  --query 'DBInstanceAutomatedBackups[0].RestoreWindow'
```

## 1. Stop every writer

Suspend autoscaling and scale each Fargate role to zero:

```bash
for role in edge track jobs; do
  aws application-autoscaling register-scalable-target --service-namespace ecs \
    --scalable-dimension ecs:service:DesiredCount --resource-id "service/$CLUSTER/$NAME-$role" \
    --suspended-state DynamicScalingInSuspended=true,DynamicScalingOutSuspended=true,ScheduledScalingSuspended=true
  aws ecs update-service --cluster "$CLUSTER" --service "$NAME-$role" --desired-count 0 >/dev/null
done
```

Stop the delivery nodes' container (instance IDs from
`just terraform::output production delivery_nodes`):

```bash
aws ssm send-command --document-name AWS-RunShellScript \
  --instance-ids i-0123456789abcdef0 i-0fedcba9876543210 \
  --parameters 'commands=["systemctl stop afluem"]'
```

## 2. Restore to a new instance

Read the settings to copy from the current instance:

```bash
aws rds describe-db-instances --db-instance-identifier "$NAME" --query 'DBInstances[0].{
  class:DBInstanceClass, subnets:DBSubnetGroup.DBSubnetGroupName,
  sgs:VpcSecurityGroups[].VpcSecurityGroupId, params:DBParameterGroups[0].DBParameterGroupName}'
```

```bash
aws rds restore-db-instance-to-point-in-time \
  --source-db-instance-identifier "$NAME" \
  --target-db-instance-identifier "$NAME-restore" \
  --restore-time "$RESTORE_TIME" \
  --db-instance-class <class> \
  --db-subnet-group-name <subnets> \
  --vpc-security-group-ids <sgs> \
  --db-parameter-group-name <params> \
  --multi-az --no-publicly-accessible --deletion-protection --copy-tags-to-snapshot
aws rds wait db-instance-available --db-instance-identifier "$NAME-restore"
```

## 3. Swap the identifiers

```bash
aws rds modify-db-instance --db-instance-identifier "$NAME" \
  --new-db-instance-identifier "$NAME-old" --apply-immediately
aws rds wait db-instance-available --db-instance-identifier "$NAME-old"
aws rds modify-db-instance --db-instance-identifier "$NAME-restore" \
  --new-db-instance-identifier "$NAME" --apply-immediately
aws rds wait db-instance-available --db-instance-identifier "$NAME"
```

The endpoint `$NAME.<id>.<region>.rds.amazonaws.com` now serves the
restored data.

## 4. Point Terraform at the restored instance

The state still holds the old instance's resource ID. Re-import the
instance under its identifier (your terminal, with your credentials):

```bash
terraform -chdir=environments/production state rm module.afluem.module.database.aws_db_instance.this
terraform -chdir=environments/production import module.afluem.module.database.aws_db_instance.this "$NAME"
```

Then review the plan with `just plan production`. Expect in-place
updates only (Performance Insights, Enhanced Monitoring, log exports,
which the restore call did not set). Stop if it replaces
`aws_db_instance.this`.

The restored instance keeps the master password it had at
`RESTORE_TIME`. If `database.password_version` changed after that time,
raise it by one more in the same apply, so RDS and the
`AFLUEM_DATABASE_URL` secret agree again.

## 5. Start the roles

```bash
aws ssm send-command --document-name AWS-RunShellScript \
  --instance-ids i-0123456789abcdef0 i-0fedcba9876543210 \
  --parameters 'commands=["systemctl start afluem"]'
for role in edge track jobs; do
  aws application-autoscaling register-scalable-target --service-namespace ecs \
    --scalable-dimension ecs:service:DesiredCount --resource-id "service/$CLUSTER/$NAME-$role" \
    --suspended-state DynamicScalingInSuspended=false,DynamicScalingOutSuspended=false,ScheduledScalingSuspended=false
  aws ecs update-service --cluster "$CLUSTER" --service "$NAME-$role" --desired-count 2 >/dev/null
done
aws ecs wait services-stable --cluster "$CLUSTER" --services "$NAME-edge" "$NAME-track" "$NAME-jobs"
```

Use each role's `min_capacity` for `--desired-count`.

## 6. Verify, then remove the old instance

- The console loads at the public URL, `/readyz` passes on every target
  group (no `*-no-healthy-target` alarm), and a test send is delivered.
- Keep `$NAME-old` until you are sure; it bills as a full instance.

```bash
aws rds modify-db-instance --db-instance-identifier "$NAME-old" --no-deletion-protection --apply-immediately
aws rds delete-db-instance --db-instance-identifier "$NAME-old" \
  --final-db-snapshot-identifier "$NAME-old-final"
```

## If it fails

- Restore call refused: the time is outside the window; read step "Values".
- A role does not become ready: read `/afluem/<name>/<role>` in CloudWatch
  Logs; a `password authentication failed` line means step 4's password
  note applies.
- To roll back the swap, rename `$NAME` to `$NAME-restore` and `$NAME-old`
  back to `$NAME`, then repeat step 4.
