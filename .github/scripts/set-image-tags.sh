#!/usr/bin/env bash

set -euo pipefail

: "${GITHUB_ENV:?GITHUB_ENV must be set}"
: "${COMPONENT:?COMPONENT must be set}"
: "${IMAGE_OWNER:?IMAGE_OWNER must be set}"
: "${IMAGE_VERSION:?IMAGE_VERSION must be set}"
: "${TAG_STRATEGY:?TAG_STRATEGY must be set}"
: "${EVENT_NAME:?EVENT_NAME must be set}"

# converts uppercase letters to lowercase.
# printf '%s' "$IMAGE_OWNER" outputs the value without adding a newline.
owner="$(printf '%s' "$IMAGE_OWNER" | tr '[:upper:]' '[:lower:]')"
commit="$(git rev-parse --short=7 HEAD)"

case "$TAG_STRATEGY" in
  branch)
    if [[ "$EVENT_NAME" == "pull_request" ]]; then
      : "${PR_NUMBER:?PR_NUMBER must be set for pull requests}"
      if [[ ! "$PR_NUMBER" =~ ^[0-9]+$ ]]; then
        echo "Invalid pull request number: $PR_NUMBER" >&2
        exit 1
      fi
      image_tag="pr-$PR_NUMBER-$commit"
    else
      : "${GITHUB_REF_NAME:?GITHUB_REF_NAME must be set}"
      branch="$(
        printf '%s' "$GITHUB_REF_NAME" |
          tr '[:upper:]' '[:lower:]' |
          # replaces every character not in the allowed set—lowercase letters, digits, _, ., and -—with a hyphen.
          # For example, feature/add-categories becomes feature-add-categories.
          sed 's#[^a-z0-9_.-]#-#g'
      )"
      image_tag="$branch-$commit"
    fi
    ;;
  semver)
    image_tag="$IMAGE_VERSION"
    ;;
  *)
    echo "Unsupported image tag strategy: $TAG_STRATEGY" >&2
    exit 1
    ;;
esac

{
  printf 'IMAGE=ghcr.io/%s/labs-%s\n' "$owner" "$COMPONENT"
  printf 'COMMIT_TAG=sha-%s\n' "$commit"
  printf 'IMAGE_TAG=%s\n' "$image_tag"
} >> "$GITHUB_ENV"
