set shell := ["bash", "-euo", "pipefail", "-c"]
set working-directory := ".."

checkov_version := "3.4.5"
platforms := "linux_amd64 linux_arm64 darwin_arm64 darwin_amd64"

[private]
default:
    @just --list quality

[doc("Format every .tf file in place")]
fmt:
    terraform fmt -recursive

[doc("Fail if a .tf file needs terraform fmt")]
fmt-check:
    terraform fmt -check -recursive -diff || { echo "run: just fmt" >&2; exit 1; }

[doc("terraform init -backend=false and validate in every module and environment")]
validate:
    .just/scripts/each-root.sh validate

[doc("tflint with the terraform and aws rulesets of .tflint.hcl, in every module and environment")]
tflint:
    tflint --init --config "$PWD/.tflint.hcl" >/dev/null
    tflint --recursive --config "$PWD/.tflint.hcl" --format compact

[doc("checkov, pinned through uvx, with .checkov.yaml")]
checkov:
    uvx --quiet --from "checkov=={{checkov_version}}" checkov --config-file .checkov.yaml

[doc("trivy misconfiguration scan with trivy.yaml; exceptions and their reasons live in .trivyignore.yaml")]
trivy:
    trivy config --config trivy.yaml --skip-version-check --quiet .

[doc("actionlint of the GitHub Actions workflows; .github/actionlint.yaml declares the ubuntu-26.04 runner label")]
workflow-check:
    actionlint

[doc("Fail if a module README's inputs and outputs differ from terraform-docs")]
docs-check:
    for m in modules/*/; do terraform-docs --config .terraform-docs.yml --output-check "$m" >/dev/null || { echo "${m}README.md is stale; run: just docs" >&2; exit 1; }; done

[doc("Regenerate the inputs and outputs of every module README")]
docs:
    for m in modules/*/; do terraform-docs --config .terraform-docs.yml "$m"; done

[doc("Fail if modules/observability names an afluem_* metric missing from modules/observability/afluem-metrics.txt, the names afluem exports")]
metrics-check:
    .just/scripts/metrics-check.sh

[doc("Every check that needs no AWS credentials")]
check: fmt-check validate tflint checkov trivy docs-check metrics-check workflow-check

[doc("Fail if an environment's .terraform.lock.hcl misses a provider or a platform that CI or macOS uses")]
lock-check:
    .just/scripts/each-root.sh lock-check {{platforms}}

[doc("check plus lock-check, as CI runs it")]
check-ci: check lock-check
