#!/usr/bin/env bash
set -euo pipefail

terraform_version="$(cat .terraform-version)"
missing=0

need() {
  local tool="$1" install="$2"
  if command -v "$tool" >/dev/null 2>&1; then
    printf '%-15s %s\n' "$tool" "$(command -v "$tool")"
  else
    printf '%-15s missing; install: %s\n' "$tool" "$install" >&2
    missing=1
  fi
}

need terraform "Terraform $terraform_version from https://developer.hashicorp.com/terraform/install (CI installs exactly that version)"
need tflint "brew install tflint, or https://github.com/terraform-linters/tflint/releases (CI: v0.66.0)"
need trivy "brew install trivy, or https://github.com/aquasecurity/trivy/releases (CI: v0.76.2)"
need terraform-docs "brew install terraform-docs, or https://github.com/terraform-docs/terraform-docs/releases (CI: v0.25.1)"
need actionlint "brew install actionlint, or https://github.com/rhysd/actionlint/releases (CI: v1.7.12)"
need uvx "brew install uv, or https://docs.astral.sh/uv/getting-started/installation/ (runs the pinned checkov)"

if command -v terraform >/dev/null 2>&1; then
  local_version="$(terraform version -json | sed -n 's/.*"terraform_version": *"\([^"]*\)".*/\1/p')"
  case "$local_version" in
    "${terraform_version%.*}".*) ;;
    *) echo "terraform $local_version is outside ${terraform_version%.*}.x; required_version is ~> $terraform_version" >&2; missing=1 ;;
  esac
fi

exit "$missing"
