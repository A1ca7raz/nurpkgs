#!/usr/bin/env bash
# Both callers check out the event commit with full history and all remote branches.
set -euo pipefail

branch=ci/last-built
base=$(git rev-parse --verify --quiet "refs/remotes/origin/$branch^{commit}" || true)

case ${1:-} in
  read)
    if [[ -n $base ]] && git merge-base --is-ancestor "$base" HEAD; then
      echo "$base"
    else
      echo "No published ancestor found, selecting all outputs" >&2
    fi ;;
  advance)
    git merge-base --is-ancestor HEAD refs/remotes/origin/main || {
      echo "Refusing to checkpoint a commit outside main" >&2
      exit 1
    }
    if [[ -n $base ]] && git merge-base --is-ancestor HEAD "$base"; then
      echo "Checkpoint already covers this commit"
      exit 0
    fi
    # A normal push also guards against a concurrent advance after checkout.
    git push origin "HEAD:refs/heads/$branch" ;;
  *) echo "Usage: $0 read|advance" >&2; exit 2 ;;
esac
