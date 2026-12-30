#!/usr/bin/env bash

set -euo pipefail

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
compose_file="$repository_root/local-db/docker-compose.yaml"
dockerfile="$repository_root/db/Dockerfile"
workflow_file="$repository_root/.github/workflows/ci.yaml"

compose_base_image="$(
  awk '
    /^  migrate:$/ { in_migrate = 1; next }
    in_migrate && /^        BASE_IMAGE:/ { print $2; exit }
  ' "$compose_file"
)"

workflow_base_image="$(
  awk '
    /^[[:space:]]*- component: migrations$/ { in_migrations = 1; next }
    in_migrations && /^[[:space:]]*- component:/ { exit }
    in_migrations && /^[[:space:]]+base_image:/ {
      sub(/^[[:space:]]+base_image:[[:space:]]*/, "")
      print
      exit
    }
  ' "$workflow_file"
)"
dockerfile_accepts_base_image="$(grep -Eq '^ARG BASE_IMAGE(=|$)' "$dockerfile" && echo true || echo false)"

if [[ -z "$compose_base_image" || -z "$workflow_base_image" || "$dockerfile_accepts_base_image" != true ]]; then
  echo "Could not find the migration base image, or the Dockerfile does not declare ARG BASE_IMAGE." >&2
  exit 1
fi

if [[ "$compose_base_image" != "$workflow_base_image" ]]; then
  echo "Migration base image mismatch:" >&2
  echo "  $compose_file: $compose_base_image" >&2
  echo "  $workflow_file: $workflow_base_image" >&2
  exit 1
fi

echo "Migration base image is consistent: $compose_base_image (Dockerfile accepts BASE_IMAGE)."
