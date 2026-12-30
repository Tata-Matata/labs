#!/usr/bin/env bash

set -euo pipefail

: "${OVERLAY_FILE:?OVERLAY_FILE must be set}"
: "${RELEASE_VERSION:?RELEASE_VERSION must be set}"

if [[ ! "$RELEASE_VERSION" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "Invalid release version: $RELEASE_VERSION" >&2
  exit 1
fi

if [[ ! -f "$OVERLAY_FILE" ]]; then
  echo "Overlay file not found: $OVERLAY_FILE" >&2
  exit 1
fi

temporary_file="$(mktemp)"
trap 'rm -f "$temporary_file"' EXIT

awk -v version="$RELEASE_VERSION" '
  /^[[:space:]]*app\.kubernetes\.io\/version:[[:space:]]*/ {
    sub(/app\.kubernetes\.io\/version:.*/, "app.kubernetes.io/version: " version)
    updated++
  }
  { print }
  END {
    if (updated != 1) {
      printf "Expected 1 app.kubernetes.io/version label, updated %d.\n", updated > "/dev/stderr"
      exit 1
    }
  }
' "$OVERLAY_FILE" > "$temporary_file"

mv "$temporary_file" "$OVERLAY_FILE"
