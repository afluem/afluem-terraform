# Upgrade Afluem

Runs the new release's migrations first, as a one-off Fargate task, then
rolls the edge, track and jobs services and restarts the delivery nodes
one at a time. Afluem releases keep each migration compatible with the
previous release's code, so old and new processes share the database
during the roll.

Blast radius: every role of one deployment. Read the release notes and
`UPGRADING.md` of the release first; a release that says otherwise
needs its own steps.

## 1. Pin the release

```bash
docker buildx imagetools inspect ghcr.io/afluem/afluem:v0.2.0
```

Copy the manifest list `Digest`, not a per-platform one.

Refresh the metric names the alarms may use from that image, then run
the checks:

```bash
docker run --rm ghcr.io/afluem/afluem:v0.2.0@sha256:<digest> metrics names \
  > modules/observability/afluem-metrics.txt
just check
```

When `metrics-check` fails, an alarm of `modules/observability` uses a
metric the release no longer exports: change the alarm in the same
change as the upgrade, or it stays without data.

## 2. Run the migrations

Set the migration task to the new release and keep the roles on the
current one:

```hcl
migrate_version      = "v0.2.0"
migrate_image_digest = "sha256:<digest from step 1>"
```

Review the plan with `just plan production`: only
`aws_ecs_task_definition.migrate` changes. Apply it from CI or your
terminal. Then run the task:

```bash
export AWS_REGION=us-east-1
just terraform::output production -json migrate_task > /tmp/migrate.json
CLUSTER=$(jq -r .cluster /tmp/migrate.json)
TASK=$(aws ecs run-task --cluster "$CLUSTER" --launch-type FARGATE \
  --task-definition "$(jq -r .task_definition /tmp/migrate.json)" \
  --network-configuration "awsvpcConfiguration={subnets=[$(jq -r '.subnet_ids|join(",")' /tmp/migrate.json)],securityGroups=[$(jq -r '.security_group_ids|join(",")' /tmp/migrate.json)],assignPublicIp=DISABLED}" \
  --query 'tasks[0].taskArn' --output text)
aws ecs wait tasks-stopped --cluster "$CLUSTER" --tasks "$TASK"
aws ecs describe-tasks --cluster "$CLUSTER" --tasks "$TASK" \
  --query 'tasks[0].containers[0].[exitCode,reason]'
```

Exit code 0 continues. Anything else: read the `migrate/` streams of
`/afluem/<name>/jobs` in CloudWatch Logs and stop here; the roles still
run the current release.

## 3. Roll the roles

Set the release for every role and clear the override:

```hcl
afluem_version       = "v0.2.0"
image_digest         = "sha256:<digest from step 1>"
migrate_version      = null
migrate_image_digest = null
```

The plan updates the task definitions of edge, track and jobs, their
services, and the delivery image parameter. Apply it, then wait:

```bash
aws ecs wait services-stable --cluster "$CLUSTER" \
  --services afluem-prod-edge afluem-prod-track afluem-prod-jobs
```

A deployment that fails its health checks rolls back on its own
(deployment circuit breaker); the services then still run the previous
release.

## 4. Restart the delivery nodes, one at a time

Each node runs `afluem-sync` before `afluem.service` starts: it reads
the image, environment, secrets, unit and CloudWatch agent parameters
under `/afluem/<name>/delivery/`, pulls the image, restarts the agent
when its configuration changed, and installs a changed unit. Running it
with `--reload` first loads a changed unit before the restart, so one
cycle applies every change of the apply:

```bash
for id in i-0123456789abcdef0 i-0fedcba9876543210; do
  cmd=$(aws ssm send-command --document-name AWS-RunShellScript --instance-ids "$id" \
    --parameters 'commands=["/usr/local/libexec/afluem-sync --reload","systemctl restart afluem","sleep 20","curl -fsS http://127.0.0.1:9090/readyz"]' \
    --query Command.CommandId --output text)
  aws ssm wait command-executed --command-id "$cmd" --instance-id "$id" || { echo "node $id is not ready; stop and read its log stream" >&2; break; }
done
```

A node that does not become ready is the only node on the new release:
fix it or set the parameter back and restart it before you go on.

The same loop applies any apply that changes the delivery parameters
without a new release: `environment`, `secret_environment`, the metric
declarations or `stop_timeout_seconds`. Terraform never stops a node
for them. Until a node is cycled it keeps the previous values; a crash
restart reads the new image and environment but loads a changed unit
only on the next cycle.

## 5. Verify

- No alarm in `<name>-*` is in ALARM.
- The console footer shows the new version.
- A test send is delivered.

## Node operating system

Terraform ignores AMI and user data changes on existing nodes. To move
a node to a newer Amazon Linux 2023, or to a changed user data
template, replace it on purpose, one node at a time,
with `terraform apply -replace='module.afluem.module.delivery.aws_instance.this["node-a"]'`
from your terminal: the interface and Elastic IPs, and so the sending
addresses, stay.
