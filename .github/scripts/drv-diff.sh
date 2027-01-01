#!/usr/bin/env bash
# drv-diff.sh [--matrix] <base> <head>
# An empty base requests a full build. --matrix includes drvPaths for caching and versions for reporting.
#
# Diffs the derivation paths of all buildable flake outputs
# (.#packages / .#legacyPackages / .#checks on x86_64-linux) between two
# revisions of this repository and prints a JSON array of "<output>.<attr>"
# strings for entries whose drvPath changed or was added.  Entries removed
# in <head> are omitted: there is nothing to build for them.
#
# <base> and <head> may each be a git ref (checked out into a temporary
# worktree) or a path to a directory containing a checkout. Directory
# arguments are evaluated as-is: with a dirty working tree, stage changes
# first (`git add -A`) or the flake will not see them.
#
# Failure rules:
#   - head evaluation failure -> exit 1
#   - base evaluation failure -> print ALL head entries (fallback full build)
#
# Runnable locally: drv-diff.sh HEAD~1 HEAD

set -euo pipefail

SYSTEM="x86_64-linux"
OUTPUTS=("packages" "legacyPackages" "checks")

log() { printf '[drv-diff] %s\n' "$*" >&2; }

matrix=false
if [[ ${1:-} == --matrix ]]; then matrix=true; shift; fi
if [ "$#" -ne 2 ]; then
  log "usage: drv-diff.sh <base> <head>"
  exit 2
fi

for cmd in git nix jq; do
  command -v "$cmd" > /dev/null || { log "ERROR: '$cmd' not found in PATH"; exit 2; }
done

BASE=$1
HEAD=$2

REPO_ROOT=$(git rev-parse --show-toplevel)
WORKTREES=()

cleanup() {
  local wt
  for wt in ${WORKTREES[@]+"${WORKTREES[@]}"}; do
    log "removing worktree $wt"
    git -C "$REPO_ROOT" worktree remove --force "$wt" || true
  done
}
trap cleanup EXIT

# resolve_target <ref-or-dir>: sets TARGET_DIR to a directory with the checkout.
TARGET_DIR=
resolve_target() {
  local target=$1 wt
  if [ -d "$target" ]; then
    TARGET_DIR=$(cd "$target" && pwd)
    log "using directory $TARGET_DIR"
    return 0
  fi
  if git -C "$REPO_ROOT" rev-parse --verify --quiet "${target}^{commit}" > /dev/null; then
    wt=$(mktemp -d /tmp/drv-diff.XXXXXX)
    log "checking out $target into worktree $wt"
    git -C "$REPO_ROOT" worktree add --detach "$wt" "$target" >&2 || return 1
    WORKTREES+=("$wt")
    TARGET_DIR=$wt
    return 0
  fi
  log "ERROR: '$target' is neither a directory nor a git ref"
  return 1
}

# Capture versions while the derivations are already being evaluated.
eval_drvs() {
  local dir=$1 output json map
  local maps=()
  for output in "${OUTPUTS[@]}"; do
    if ! json=$(cd "$dir" && nix eval --json ".#${output}.${SYSTEM}" \
      --apply 'builtins.mapAttrs (_: drv: {
        path = drv.drvPath or null;
        version = (builtins.tryEval (drv.version or "")).value;
      })'); then
      log "ERROR: evaluation of .#${output}.${SYSTEM} failed in $dir"
      return 1
    fi
    map=$(jq -ce --arg o "$output" 'with_entries(.key = "\($o).\(.key)")' <<< "$json") || return 1
    maps+=("$map")
  done
  printf '%s\n' "${maps[@]}" | jq -s 'add'
}

resolve_target "$HEAD"
HEAD_JSON=$(eval_drvs "$TARGET_DIR") || { log "head ($HEAD) evaluation failed"; exit 1; }
BASE_JSON='{}'
if [[ -n $BASE ]]; then
  if ! resolve_target "$BASE" || ! BASE_JSON=$(eval_drvs "$TARGET_DIR"); then
    log "base ($BASE) unavailable; falling back to full build"
    BASE_JSON='{}'
  fi
fi

jq -cn --argjson base "$BASE_JSON" --argjson head "$HEAD_JSON" --argjson matrix "$matrix" --arg arch "$SYSTEM" '
  [$head | keys[] as $k | select($head[$k].path != null and $head[$k].path != $base[$k].path) |
    if $matrix then
      ($k | split(".")) as $parts |
      {output: $parts[0], arch: $arch, package: ($parts[1:] | join(".")),
       drvPath: $head[$k].path, version: ($head[$k].version // "")}
    else $k end]'
