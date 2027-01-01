#!/usr/bin/env bash

rev() { .github/scripts/lock-rev-info.sh "$@"; }

fmt_rev() {
  local rev=${1%% *} date=${1#*\(}
  printf '%s-%s' "$rev" "${date%)}"
}

output() {
  local marker
  marker="end_$(cat /proc/sys/kernel/random/uuid)"
  { echo "$1<<$marker"; cat; echo "$marker"; } >> "$GITHUB_OUTPUT"
}

versions() {
  local name=$1 packages p version
  packages=$(nix eval --json ".#updater.x86_64-linux.$name.packages" | jq -er 'arrays | .[]')
  while read -r p; do
    version=$(nix eval --raw ".#packages.x86_64-linux.$p.version" 2>/dev/null || echo '?')
    echo "$p $version"
  done <<< "$packages" | sort
}

package_text() {
  local name=$1 before=$2 after=$3 count old new
  count=$(wc -l < "$after")
  PR_BODY="### Changelog of packages"$'\n'$(join "$before" "$after" |
    awk '{printf "- **%s**: %s -> %s\n", $1, $2, $3}')
  if [ "$count" -eq 1 ]; then
    read -r _ old < "$before"
    read -r _ new < "$after"
    PR_TITLE="$name: $old -> $new"
    # shellcheck disable=SC2034
    PR_ENTRY="- $PR_TITLE"
  else
    PR_TITLE="$name: bump $count packages"
    # shellcheck disable=SC2034
    PR_ENTRY="- $name: $count packages updated"
  fi
}

# Update the lock and describe it relative to the current main checkout.
update_lock() {
  local name=$1 base=$2 title_name=$1 i old new
  local -a inputs=("$name") compat=()
  cp flake.lock "$base"
  if [[ $name == primary ]]; then
    title_name=nixpkgs
    local config
    config=$(jq -er '.primaryFlakeInputs | .[]' .github/ci-config.json)
    mapfile -t inputs <<< "$config"
    config=$(jq -r '.compatibilityInputs[]' .github/ci-config.json)
    if [[ -n $config ]]; then mapfile -t compat <<< "$config"; fi
  fi
  nix flake update "${inputs[@]}"
  if (( ${#compat[@]} )) && ! cmp -s "$base" flake.lock; then
    nix flake update "${compat[@]}"
  fi

  PR_TITLE="$title_name: $(fmt_rev "$(rev "$base" "$title_name")") -> $(fmt_rev "$(rev flake.lock "$title_name")")"
  PR_BODY='### Changelog of flake inputs'
  for i in "${inputs[@]}" "${compat[@]}"; do
    old=$(rev "$base" "$i")
    new=$(rev flake.lock "$i")
    [ "$old" = "$new" ] || PR_BODY+=$'\n'$(printf -- '- **%s**: %s -> %s' "$i" "$old" "$new")
  done
}
