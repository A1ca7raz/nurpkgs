#!/usr/bin/env bash
set -euo pipefail

# Query by owner and branch. An API error must stop scheduling.
open=$(gh api --method GET "repos/$GH_REPO/pulls" -f state=open -f base=main \
  -f head="${GH_REPO%%/*}:update/flake/primary" | jq -er 'arrays | length')
if (( open > 0 )); then
  echo 'Primary update is awaiting review.'
  echo skip=true >> "$GITHUB_OUTPUT"
else
  echo skip=false >> "$GITHUB_OUTPUT"
fi
