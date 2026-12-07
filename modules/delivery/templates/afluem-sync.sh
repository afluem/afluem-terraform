#!/bin/bash
set -euo pipefail
source /etc/afluem/node.conf
export AWS_REGION
umask 077

retry() {
  local attempts="$1" delay="$2" n=1
  shift 2
  until "$@"; do
    if [ "$n" -ge "$attempts" ]; then
      echo "afluem-sync: giving up after $n attempts: $1" >&2
      return 1
    fi
    echo "afluem-sync: attempt $n of $attempts failed: $1; retrying in $delay s" >&2
    sleep "$delay"
    n=$((n + 1))
    delay=$((delay * 2))
  done
}

param() {
  retry 5 2 aws ssm get-parameter --with-decryption --name "$PARAMETER_PREFIX/$1" --query Parameter.Value --output text
}

replace_if_changed() {
  if cmp -s "$1" "$2"; then
    return 1
  fi
  install -m "$3" "$1" "$2"
}

install -d -m 0700 /run/afluem
work="$(mktemp -d /run/afluem/sync.XXXXXX)"
trap 'rm -rf "$work"' EXIT

param unit > "$work/afluem.service"
param cloudwatch-agent > "$work/amazon-cloudwatch-agent.json"
param "nodes/$AFLUEM_NODE_ID/prometheus" > "$work/prometheus.yaml"
param image > "$work/image"
param secrets > "$work/secrets"
param environment > "$work/env"
echo >> "$work/env"
echo "AFLUEM_NODE_ID=$AFLUEM_NODE_ID" >> "$work/env"
while IFS='=' read -r name arn || [ -n "${name:-}" ]; do
  [ -n "$name" ] || continue
  value="$(retry 5 2 aws secretsmanager get-secret-value --secret-id "$arn" --query SecretString --output text)"
  printf '%s=%s\n' "$name" "$value" >> "$work/env"
done < "$work/secrets"

retry 5 5 docker pull --quiet "$(cat "$work/image")" > /dev/null

agent_dir=/opt/aws/amazon-cloudwatch-agent/etc
agent_changed=0
replace_if_changed "$work/prometheus.yaml" "$agent_dir/prometheus.yaml" 0644 && agent_changed=1
replace_if_changed "$work/amazon-cloudwatch-agent.json" "$agent_dir/amazon-cloudwatch-agent.json" 0644 && agent_changed=1
if [ "$agent_changed" = 1 ] || ! systemctl is-active --quiet amazon-cloudwatch-agent; then
  /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl -a fetch-config -m ec2 -s -c "file:$agent_dir/amazon-cloudwatch-agent.json"
fi

if replace_if_changed "$work/afluem.service" /etc/systemd/system/afluem.service 0644; then
  if [ "${1:-}" = "--reload" ]; then
    systemctl daemon-reload
  else
    echo "afluem-sync: afluem.service changed; it applies after: afluem-sync --reload && systemctl restart afluem" >&2
  fi
fi

install -m 0644 "$work/image" /run/afluem/image
install -m 0600 "$work/env" /run/afluem/env
