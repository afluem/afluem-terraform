#!/usr/bin/env bash
set -euo pipefail

list=modules/observability/afluem-metrics.txt
[[ -s "$list" ]] || { echo "metrics-check: $list is missing or empty" >&2; exit 1; }

failed=0
while IFS= read -r name; do
  base="$name"
  for suffix in _bucket _count _sum; do
    [[ "$name" == *"$suffix" ]] && base="${name%"$suffix"}"
  done
  if ! grep -qxF -e "$name" -e "$base" "$list"; then
    echo "metrics-check: modules/observability uses $name, which afluem does not export ($list)" >&2
    failed=1
  fi
done < <(grep -ohE 'afluem_[a-z0-9_]+' modules/observability/*.tf | sort -u)
exit "$failed"
