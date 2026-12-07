set shell := ["bash", "-euo", "pipefail", "-c"]

mod quality ".just/quality.just"
mod terraform ".just/terraform.just"

[private]
default:
    @just --list --list-submodules

[doc("Report the local tools check needs and how to install the missing ones")]
setup:
    .just/scripts/setup.sh

[doc("Format every .tf file in place")]
fmt:
    just quality::fmt

[doc("Formatting, validate without a backend, tflint, checkov, trivy, module READMEs, afluem metric names, workflows; needs no AWS credentials")]
check:
    just quality::check

[doc("check plus the lock file check, as CI runs it")]
check-ci:
    just quality::check-ci

[doc("Regenerate the inputs and outputs tables of every module README with terraform-docs")]
docs:
    just quality::docs

[doc("terraform plan of a stack under environments/; yours or CI's step, never an agent's")]
plan stack *args:
    just terraform::plan {{stack}} {{args}}

commit_pattern := '^(feat|fix|perf|revert|docs|build|ci|chore|refactor|test)(\([a-z0-9-]+\))?!?: [^A-Z].*$'

[doc("Check that a pull request title is a Conventional Commit; squash merge makes it the commit on main")]
title-check title:
    #!/usr/bin/env bash
    set -euo pipefail
    title={{quote(title)}}
    pattern='{{commit_pattern}}'
    if [[ ! "$title" =~ $pattern ]]; then
      echo "\"$title\" is not <type>(<scope>): <summary> with a lowercase summary" >&2; exit 1
    elif (( ${#title} > 80 )); then
      echo "\"$title\" is longer than 80 characters" >&2; exit 1
    fi

[doc("Check that every commit title in a range is a Conventional Commit, as CI does")]
commit-check range:
    #!/usr/bin/env bash
    set -euo pipefail
    pattern='{{commit_pattern}}'
    failed=0
    while IFS= read -r line; do
      sha="${line%% *}"; title="${line#* }"
      [[ "$title" == Merge\ * ]] && continue
      if [[ ! "$title" =~ $pattern ]]; then
        echo "$sha: \"$title\" is not <type>(<scope>): <summary> with a lowercase summary" >&2; failed=1
      elif (( ${#title} > 80 )); then
        echo "$sha: \"$title\" is longer than 80 characters" >&2; failed=1
      fi
    done < <(git log --format='%h %s' "{{range}}")
    git rev-list --quiet "{{range}}" || { echo "commit-check: cannot read the range {{range}}" >&2; exit 1; }
    exit "$failed"
