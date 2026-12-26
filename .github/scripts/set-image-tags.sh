#!/usr/bin/env bash

set -euo pipefail

: "${GITHUB_ENV:?GITHUB_ENV must be set}"
: "${GITHUB_OUTPUT:?GITHUB_OUTPUT must be set}"
: "${COMPONENT:?COMPONENT must be set}"
: "${IMAGE_OWNER:?IMAGE_OWNER must be set}"
: "${EVENT_NAME:?EVENT_NAME must be set}"

owner="$(printf '%s' "$IMAGE_OWNER" | tr '[:upper:]' '[:lower:]')"
commit="$(git rev-parse HEAD)"

if [[ "$EVENT_NAME" == "pull_request" ]]; then
  : "${PR_NUMBER:?PR_NUMBER must be set for pull requests}"
  if [[ ! "$PR_NUMBER" =~ ^[0-9]+$ ]]; then
    echo "Invalid pull request number: $PR_NUMBER" >&2
    exit 1
  fi
  image_tag="pr-$PR_NUMBER-${commit:0:7}"
else
  image_tag="sha-$commit"
fi

{
  printf 'IMAGE=ghcr.io/%s/labs-%s\n' "$owner" "$COMPONENT"
  printf 'IMAGE_TAG=%s\n' "$image_tag"
} >> "$GITHUB_ENV"

{
  printf 'image_tag=%s\n' "$image_tag"
} >> "$GITHUB_OUTPUT"
