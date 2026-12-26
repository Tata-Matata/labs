#!/usr/bin/env bash

set -euo pipefail

# Require the GitOps repository, overlay update, and pull-request details.
: "${GITOPS_DIRECTORY:?GITOPS_DIRECTORY must be set}"
: "${GITOPS_REPOSITORY:?GITOPS_REPOSITORY must be set}"
: "${OVERLAY_FILE:?OVERLAY_FILE must be set}"
: "${IMAGE_TAG:?IMAGE_TAG must be set}"
: "${TARGET_BRANCH:?TARGET_BRANCH must be set}"
: "${UPDATE_BRANCH:?UPDATE_BRANCH must be set}"
: "${PR_TITLE:?PR_TITLE must be set}"
: "${PR_BODY:?PR_BODY must be set}"
: "${GH_TOKEN:?GH_TOKEN must be set}"

# Avoid proposing staging images for a commit that is no longer at the source branch head.
if [[ -n "${EXPECTED_HEAD_SHA:-}" ]]; then
  current_head="$(git rev-parse HEAD)"
  if [[ "$current_head" != "$EXPECTED_HEAD_SHA" ]]; then
    echo "::warning::Skipping $OVERLAY_FILE update because the source branch advanced while images were being processed."
    exit 0
  fi
fi

script_directory="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$GITOPS_DIRECTORY"

# Start from the latest target branch so the pull request is based on current GitOps state.
git fetch origin "$TARGET_BRANCH"
git checkout --force -B "$UPDATE_BRANCH" FETCH_HEAD

bash "$script_directory/set-overlay-image-tag.sh"
if [[ -n "${RELEASE_VERSION:-}" ]]; then
  bash "$script_directory/set-release-version.sh"
fi

if git diff --quiet -- "$OVERLAY_FILE"; then
  echo "$OVERLAY_FILE already uses image tag $IMAGE_TAG."
  exit 0
fi

# Commit the overlay change using GitHub Actions' bot identity.
git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
git add "$OVERLAY_FILE"
git commit -m "$PR_TITLE"

# Update the automation branch with a lease so concurrent changes are not lost.
remote_update_sha="$(git ls-remote --heads origin "$UPDATE_BRANCH" | awk 'NR == 1 { print $1 }')"

if [[ -n "$remote_update_sha" ]]; then
  git push --force-with-lease="refs/heads/$UPDATE_BRANCH:$remote_update_sha" \
    origin "HEAD:refs/heads/$UPDATE_BRANCH"
else
  git push --force-with-lease="refs/heads/$UPDATE_BRANCH:" \
    origin "HEAD:refs/heads/$UPDATE_BRANCH"
fi

# Reuse an open pull request for this branch, or create one if needed.
pr_number="$(
  gh pr list \
    --repo "$GITOPS_REPOSITORY" \
    --state open \
    --base "$TARGET_BRANCH" \
    --head "$UPDATE_BRANCH" \
    --json number \
    --jq '.[0].number // empty'
)"

if [[ -z "$pr_number" ]]; then
  gh pr create \
    --repo "$GITOPS_REPOSITORY" \
    --base "$TARGET_BRANCH" \
    --head "$UPDATE_BRANCH" \
    --title "$PR_TITLE" \
    --body "$PR_BODY"
fi
