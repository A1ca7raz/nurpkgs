#!/usr/bin/env bash
set -euo pipefail

base=${BASE:-}
if [[ ${FULL_BUILD:-false} == true ]]; then base=; fi
entries=$(.github/scripts/drv-diff.sh --matrix "$base" "${HEAD:-.}")
echo "entries=$entries" >> "$GITHUB_OUTPUT"
echo "Build matrix: $entries"
