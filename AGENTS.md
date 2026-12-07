# AGENTS.md

Instructions for coding agents working on this repository.

## Commands

- `just check`: `terraform fmt -check`, `init -backend=false` and
  `validate` in every module and environment, tflint, checkov (pinned,
  through `uvx`), trivy, terraform-docs drift of module READMEs,
  `quality::metrics-check` (every `afluem_*` name in the `.tf` files
  of `modules/observability` is listed in
  `modules/observability/afluem-metrics.txt`), and actionlint of the
  workflows (`quality::workflow-check`;
  `.github/actionlint.yaml` declares the `ubuntu-26.04` runner label,
  which actionlint does not know yet). Run
  it before and after a change; a change is done when it passes. It
  needs no AWS credentials.
- `just check-ci`: what CI runs (adds the lock file check, which
  downloads providers for every platform).
- `just fmt`, `just docs`: format, and regenerate module READMEs.
- `just setup`: lists missing tools and how to install them.
- Agents never run `plan` or `apply`, in any form. Stop at `just check`
  and list the resources the plan should touch.

## Layout

- `modules/afluem`: one deployment; the only module a caller needs.
- `modules/network`, `secrets`, `database`, `service`, `delivery`,
  `dns`, `observability`: the parts it wires. `service` runs edge, track
  or jobs on Fargate; `delivery` runs the delivery nodes on EC2.
- `environments/production`: the example stack, with a partial S3
  backend (`backend.hcl.example`) and a committed `.terraform.lock.hcl`
  for linux and darwin, amd64 and arm64.
- `.just/`: recipe modules and `scripts/` (`each-root.sh` runs validate
  and the lock check in every root; `terraform-ops.sh` runs stack
  commands and refuses apply and destroy).
- `docs/runbooks/`: operator procedures.

## Rules

### Contract with Afluem

- Roles and ports come from the Afluem architecture: `AFLUEM_MODES` is
  `edge`, `track`, `jobs` or `delivery`; admin on 9090
  (`/healthz`, `/readyz`, `/metrics`); edge HTTP 8080 and submission
  2587 behind the NLB's 587; track 8081 and 8443; delivery binds 25, 80
  and 443 on the host. The tracking name is `track.<hostname>`
  (`local.track_hostname`), the name Afluem tells customers to CNAME
  to (`domains.TrackHost`); it is derived, not a variable. A change to
  an Afluem variable name or port
  changes `modules/afluem/main.tf` (`local.ports`, `role_environment`),
  the README table and the module READMEs together.
- `modules/observability/afluem-metrics.txt` is the output of
  `afluem metrics names` (`docs/src/snippets/metrics.txt` in the afluem
  repository) at the release the module targets. Refresh it with every
  upgrade (`docs/runbooks/upgrade.md`), never by hand; an alarm or
  metric declaration uses only names it lists.
- Afluem manages the secondary private IPs of delivery interfaces and
  the Elastic IPs tagged `afluem=sending`. Never manage them in
  Terraform, and keep `ignore_changes` on the interface's IP attributes.
- The IP management policy in `modules/delivery` mirrors the policy of
  the Afluem Amazon EC2 guide; change both together. It never grants
  `ec2:ResetAddressAttribute`.
- `AFLUEM_SECRET_KEY` and the database password never enter the plan or
  the state: ephemeral resources and write-only arguments only.

### Terraform

- Providers pinned exactly in every `versions.tf` (aws, random), the
  same version everywhere; bump them together and run
  `just terraform::lock production`.
- Look up arguments in the provider schema or registry; never guess one.
  `terraform validate` must report no deprecation warning.
- Every taggable resource takes the environment's `default_tags`; set a
  per-resource `tags` block only for `Name` or a tag Afluem reads.
- Fix checkov and trivy findings. An exception is a
  `#checkov:skip=<ID>: <reason>` line in the resource or an entry with a
  `statement` in `.trivyignore.yaml`.
- No comments in `.tf` files other than those markers.
- Variables have a description and a type; validate what a caller can
  get wrong, with an error that says what to set.

### Documentation

- Module READMEs: prose above `<!-- BEGIN_TF_DOCS -->`, the tables
  below come from `just docs`.
- A change to behavior an operator sees updates the README, the module
  README and the runbook that describes it, in the same change.
- Plain ASCII, en-US; example people `ana@example.com`,
  `bia@example.com`, domains under `example.com`.

### Commits

- Conventional Commits, title at most 80 characters, lowercase summary;
  CI checks them (`just title-check`, `just commit-check`).
  release-please builds the changelog from `feat`, `fix`, `perf` and
  `revert`.
