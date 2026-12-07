set shell := ["bash", "-euo", "pipefail", "-c"]
set working-directory := ".."

[private]
default:
    @just --list terraform

[doc("List the stacks under environments/")]
list:
    .just/scripts/terraform-ops.sh list

[doc("terraform init of a stack with its backend.hcl, then lock providers for every platform")]
init stack:
    .just/scripts/terraform-ops.sh init {{stack}}

[doc("terraform validate of a stack, without a backend")]
validate stack:
    .just/scripts/terraform-ops.sh validate {{stack}}

[doc("Lock the providers of a stack for linux_amd64, linux_arm64, darwin_arm64 and darwin_amd64")]
lock stack:
    .just/scripts/terraform-ops.sh lock {{stack}}

[doc("terraform plan of a stack; yours or CI's step, never an agent's")]
plan stack *args:
    .just/scripts/terraform-ops.sh plan {{stack}} {{args}}

[doc("terraform output of a stack")]
output stack *args:
    .just/scripts/terraform-ops.sh output {{stack}} {{args}}
