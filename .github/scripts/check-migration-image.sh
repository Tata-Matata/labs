#!/usr/bin/env bash

set -euo pipefail

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
compose_file="$repository_root/local-db/docker-compose.yml"
kubernetes_file="$repository_root/k8s/database/migration-job.yaml"

compose_image="$(
  awk '
    /^  migrate:$/ { in_migrate = 1; next }
    in_migrate && /^    image:/ { print $2; exit }
  ' "$compose_file"
)"

kubernetes_image="$(
  awk '
    /^[[:space:]]*- name: migrate$/ { in_migrate = 1; next }
    in_migrate && /^[[:space:]]*image:/ { print $2; exit }
  ' "$kubernetes_file"
)"

if [[ -z "$compose_image" || -z "$kubernetes_image" ]]; then
  echo "Could not find the migrate image in both manifests." >&2
  exit 1
fi

if [[ "$compose_image" != "$kubernetes_image" ]]; then
  echo "Migration image mismatch:" >&2
  echo "  $compose_file: $compose_image" >&2
  echo "  $kubernetes_file: $kubernetes_image" >&2
  exit 1
fi

echo "Migration images match: $compose_image"
