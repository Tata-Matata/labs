#!/usr/bin/env bash

set -euo pipefail

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
compose_file="$repository_root/local-db/docker-compose.yml"
dockerfile="$repository_root/db/Dockerfile"
kubernetes_file="$repository_root/k8s/database/migration-job.yaml"

compose_base_image="$(
  awk '
    /^  migrate:$/ { in_migrate = 1; next }
    in_migrate && /^        BASE_IMAGE:/ { print $2; exit }
  ' "$compose_file"
)"

dockerfile_base_image="$(sed -n 's/^ARG BASE_IMAGE=//p' "$dockerfile")"
kubernetes_image="$(awk '/^[[:space:]]*- name: migrate$/ { found=1; next } found && /^[[:space:]]*image:/ { print $2; exit }' "$kubernetes_file")"

if [[ -z "$compose_base_image" || -z "$dockerfile_base_image" || -z "$kubernetes_image" ]]; then
  echo "Could not find the migration base and deployment images." >&2
  exit 1
fi

if [[ "$compose_base_image" != "$dockerfile_base_image" ]]; then
  echo "Migration base image mismatch:" >&2
  echo "  $compose_file: $compose_base_image" >&2
  echo "  $dockerfile: $dockerfile_base_image" >&2
  exit 1
fi

if [[ "$kubernetes_image" != */labs-migrations:* ]]; then
  echo "The Kubernetes migration Job must use the packaged labs-migrations image." >&2
  echo "  $kubernetes_file: $kubernetes_image" >&2
  exit 1
fi

echo "Migration image is consistent: $compose_base_image -> $kubernetes_image"
