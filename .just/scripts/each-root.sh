#!/usr/bin/env bash
set -euo pipefail

usage() {
  echo "usage: each-root.sh validate | lock-check <platform>..." >&2
  exit 2
}

[ $# -ge 1 ] || usage
command="$1"
shift

export TF_PLUGIN_CACHE_DIR="${TF_PLUGIN_CACHE_DIR:-$HOME/.cache/terraform/plugins}"
export TF_IN_AUTOMATION=1
mkdir -p "$TF_PLUGIN_CACHE_DIR"

validate_root() {
  local dir="$1" hint="read the error above"
  local args=(-chdir="$dir" init -backend=false -input=false -no-color)
  case "$dir" in
    environments/*)
      args+=(-lockfile=readonly)
      hint="if a provider is missing from .terraform.lock.hcl, run: just terraform::lock ${dir#environments/}"
      ;;
  esac
  if ! out="$(terraform "${args[@]}" 2>&1)"; then
    echo "$out" >&2
    echo "$dir: terraform init failed; $hint" >&2
    return 1
  fi
  terraform -chdir="$dir" validate -no-color >/dev/null || {
    terraform -chdir="$dir" validate -no-color >&2 || true
    echo "$dir: terraform validate failed" >&2
    return 1
  }
  echo "$dir: valid"
}

lock_check_root() {
  local dir="$1"
  shift
  local lock="$dir/.terraform.lock.hcl"
  if [ ! -f "$lock" ]; then
    echo "$lock is missing; run: just terraform::lock ${dir#environments/}" >&2
    return 1
  fi
  local backup
  backup="$(mktemp)"
  cp "$lock" "$backup"
  local flags=()
  for p in "$@"; do flags+=("-platform=$p"); done
  if ! out="$(terraform -chdir="$dir" init -backend=false -input=false -no-color -lockfile=readonly 2>&1 && TF_PLUGIN_CACHE_DIR= terraform -chdir="$dir" providers lock -no-color "${flags[@]}" 2>&1)"; then
    cp "$backup" "$lock"
    rm -f "$backup"
    echo "$out" >&2
    return 1
  fi
  if ! diff -u "$backup" "$lock"; then
    cp "$backup" "$lock"
    rm -f "$backup"
    echo "$lock does not cover every provider and platform ($*); run: just terraform::lock ${dir#environments/}" >&2
    return 1
  fi
  rm -f "$backup"
  echo "$lock: covers $*"
}

failed=0
case "$command" in
  validate)
    for dir in modules/*/ environments/*/; do
      validate_root "${dir%/}" || failed=1
    done
    ;;
  lock-check)
    [ $# -ge 1 ] || usage
    for dir in environments/*/; do
      lock_check_root "${dir%/}" "$@" || failed=1
    done
    ;;
  *)
    usage
    ;;
esac
exit "$failed"
