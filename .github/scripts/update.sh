#!/usr/bin/env bash
set -euo pipefail
source .github/scripts/ci-lib.sh

target=$1
type=${target%%/*}
name=${target#*/}
status_dir=${RUNNER_TEMP:-/tmp}/status
record() { mkdir -p "$status_dir"; cat > "$status_dir/entry.md"; }

if [ "$type" = flake ]; then
  base=$(mktemp)
  update_lock "$name" "$base"
  if git diff --quiet flake.lock; then
    echo changed=false >> "$GITHUB_OUTPUT"
    [ "$name" = primary ] || record <<< "- $name: up to date"
    exit
  fi
  if [ "$name" = primary ]; then
    tail -n +2 <<< "$PR_BODY" | sed 's/\*\*//g' > "${RUNNER_TEMP:-/tmp}/update-changes"
  else
    new_lock=$(mktemp)
    cp flake.lock "$new_lock"
    cp "$base" flake.lock
    before=$(nix eval --json .#packages.x86_64-linux --apply \
      'builtins.mapAttrs (n: p: (builtins.tryEval (p.version or "?")).value)')
    cp "$new_lock" flake.lock
    after=$(nix eval --json .#packages.x86_64-linux --apply \
      'builtins.mapAttrs (n: p: (builtins.tryEval (p.version or "?")).value)')
    changes=$(jq -rn --argjson before "$before" --argjson after "$after" \
      '$before | to_entries[] | select($after[.key] != .value) | "  - \(.key): \(.value) -> \($after[.key])"')
    PR_ENTRY="- $name: $(rev "$base" "$name") -> $(rev flake.lock "$name")"
    [ -z "$changes" ] || PR_ENTRY+=$'\n'$changes
    record <<< "$PR_ENTRY"
  fi
else
  before=$(mktemp)
  after=$(mktemp)
  versions "$name" > "$before"
  nix run ".#updater.x86_64-linux.$name.script"
  changes=$(git status --porcelain)
  if [[ -z $changes ]]; then
    echo changed=false >> "$GITHUB_OUTPUT"
    record <<< "- $name: up to date"
    exit
  fi
  versions "$name" > "$after"
  package_text "$name" "$before" "$after"
  record <<< "$PR_ENTRY"
fi

echo changed=true >> "$GITHUB_OUTPUT"
output title <<< "$PR_TITLE"
output body <<< "$PR_BODY"
