#!/usr/bin/env bash

set -euo pipefail

: "${OVERLAY_FILE:?OVERLAY_FILE must be set}"
: "${IMAGE_TAG:?IMAGE_TAG must be set}"

if [[ ! "$IMAGE_TAG" =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}$ ]]; then
  echo "Invalid image tag: $IMAGE_TAG" >&2
  exit 1
fi

if [[ ! -f "$OVERLAY_FILE" ]]; then
  echo "Overlay file not found: $OVERLAY_FILE" >&2
  exit 1
fi

temporary_file="$(mktemp)"
trap 'rm -f "$temporary_file"' EXIT

awk -v tag="$IMAGE_TAG" '
  /^[[:space:]]*images:[[:space:]]*$/ {
    in_images = 1
    print
    next
  }
  in_images && /^[^[:space:]]/ {
    in_images = 0
  }
  in_images && /^[[:space:]]+newTag:[[:space:]]*/ {
    sub(/newTag:.*/, "newTag: " tag)
    updated++
  }
  { print }
  END {
    if (updated != 3) {
      printf "Expected 3 image newTag fields, updated %d.\n", updated > "/dev/stderr"
      exit 1
    }
  }
' "$OVERLAY_FILE" > "$temporary_file"

mv "$temporary_file" "$OVERLAY_FILE"
