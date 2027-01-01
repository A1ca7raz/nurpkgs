#!/usr/bin/env bash
set -euo pipefail

dir=pkgs/by-name/fcitx5-pinyin-zhwiki

release=$(curl -fsSL \
  -H "Accept: application/vnd.github+json" \
  https://api.github.com/repos/felixonmars/fcitx5-pinyin-zhwiki/releases/latest)
asset=$(jq -er '
  [.assets[] | select(.name | test("^zhwiki-[0-9]+\\.dict$"))]
  | if length == 1 then .[0]
    else error("expected exactly one zhwiki dictionary asset")
    end
' <<< "$release")
version=$(jq -er '.name | capture("^zhwiki-(?<version>[0-9]+)\\.dict$").version' <<< "$asset")
url=$(jq -er '.browser_download_url' <<< "$asset")

if [ "$(nix eval --raw --file "$dir/version.nix" url)" = "$url" ]; then
  exit 0
fi

hash=$(nix store prefetch-file --json "$url" | jq -er .hash)
tmp=$(mktemp "$dir/.version.nix.XXXXXX")
trap 'rm -f "$tmp"' EXIT
cat > "$tmp" <<EOF
{
  version = "$version";
  url = "$url";
  hash = "$hash";
}
EOF
chmod 644 "$tmp"
mv "$tmp" "$dir/version.nix"
