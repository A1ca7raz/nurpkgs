#!/usr/bin/env bash
set -euo pipefail

# Matrix jobs already evaluated the derivation. Manual builds only have the installable.
drv=${DRV_PATH:-}
if [[ -z $drv ]]; then
  drv=$(nix eval --raw "$INSTALLABLE.drvPath")
fi
[[ -n $drv ]] || exit 1
hash=$(printf '%s' "$drv" | sha256sum)
echo "hash=${hash%% *}" >> "$GITHUB_OUTPUT"
