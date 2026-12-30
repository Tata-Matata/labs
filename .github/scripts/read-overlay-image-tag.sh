#!/usr/bin/env bash

set -euo pipefail

: "${OVERLAY_FILE:?OVERLAY_FILE must be set}"
: "${GITHUB_OUTPUT:?GITHUB_OUTPUT must be set}"

mapfile -t image_tags < <(
  awk '
    /^[[:space:]]*newTag:[[:space:]]*/ {
      sub(/^[[:space:]]*newTag:[[:space:]]*/, "")
      print
    }
  ' "$OVERLAY_FILE"
)

if [[ "${#image_tags[@]}" -ne 3 ]]; then
  echo "Expected 3 image tags in $OVERLAY_FILE, found ${#image_tags[@]}." >&2
  exit 1
fi

source_tag="${image_tags[0]}"
if [[ ! "$source_tag" =~ ^sha-[0-9a-f]{40}$ ]]; then
  echo "Staging overlay does not reference a full commit-SHA image tag: $source_tag" >&2
  exit 1
fi

for image_tag in "${image_tags[@]}"; do
  if [[ "$image_tag" != "$source_tag" ]]; then
    echo "Staging image tags do not match: $source_tag != $image_tag" >&2
    exit 1
  fi
done

printf 'source_tag=%s\n' "$source_tag" >> "$GITHUB_OUTPUT"
