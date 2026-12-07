#!/usr/bin/env bash
set -euo pipefail

platforms=(linux_amd64 linux_arm64 darwin_arm64 darwin_amd64)

usage() {
  cat >&2 <<'USAGE'
usage: terraform-ops.sh list
       terraform-ops.sh init|validate|lock <stack>
       terraform-ops.sh plan|output <stack> [terraform args...]

A stack is a directory under environments/, such as production.
apply and destroy are not recipes: they run from CI or your own terminal.
USAGE
  exit 2
}

stacks() {
  for dir in environments/*/; do
    [ -f "${dir}backend.tf" ] && basename "$dir"
  done
}

[ $# -ge 1 ] || usage
command="$1"
shift

case "$command" in
  apply | destroy)
    echo "terraform $command is not a recipe: run it from CI or your own terminal after reviewing the plan" >&2
    exit 1
    ;;
  list)
    stacks
    exit 0
    ;;
esac

[ $# -ge 1 ] || usage
stack="$1"
shift
dir="environments/$stack"
if [ ! -d "$dir" ]; then
  echo "no stack \"$stack\"; stacks: $(stacks | tr '\n' ' ')" >&2
  exit 1
fi

export TF_PLUGIN_CACHE_DIR="${TF_PLUGIN_CACHE_DIR:-$HOME/.cache/terraform/plugins}"
mkdir -p "$TF_PLUGIN_CACHE_DIR"

lock() {
  local flags=()
  for p in "${platforms[@]}"; do flags+=("-platform=$p"); done
  TF_PLUGIN_CACHE_DIR= terraform -chdir="$dir" providers lock "${flags[@]}"
}

case "$command" in
  init)
    if [ ! -f "$dir/backend.hcl" ]; then
      echo "$dir/backend.hcl is missing; copy $dir/backend.hcl.example and set your state bucket" >&2
      exit 1
    fi
    terraform -chdir="$dir" init -input=false -backend-config=backend.hcl
    lock
    ;;
  validate)
    terraform -chdir="$dir" init -backend=false -input=false -lockfile=readonly >/dev/null
    terraform -chdir="$dir" validate
    ;;
  lock)
    terraform -chdir="$dir" init -backend=false -input=false -upgrade >/dev/null
    lock
    ;;
  plan | output)
    terraform -chdir="$dir" "$command" "$@"
    ;;
  *)
    usage
    ;;
esac
