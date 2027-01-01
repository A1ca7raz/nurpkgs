#!/usr/bin/env bash
set -euo pipefail
source .github/scripts/ci-lib.sh

# Missing artifacts (for example a lost runner) must not look like success.
shopt -s nullglob
files=(results/*.json results/*/result.json)
report=$(jq -sc --argjson entries "$ENTRIES" '
  INDEX(.[]; [.output, .package] | tojson) as $results |
  $entries | map(. + {result: ($results[[.output,.package] | tojson].result // "missing")})
' "${files[@]}" </dev/null)
total=$(jq length <<< "$report")
failed=$(jq '[.[] | select(.result != "success")] | length' <<< "$report")
url="$GITHUB_SERVER_URL/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID"
date="${COMMIT_TS:0:4}${COMMIT_TS:5:2}${COMMIT_TS:8:2}"
header="$total built"
if (( failed )); then
  header="$failed/$total failed or missing"
elif [[ $BUILD_RESULT != success ]]; then
  header="workflow failed after builds"
fi

{
  echo "nurpkgs@[${GITHUB_SHA:0:7} ($date)]($COMMIT_URL) — [$header]($url)"
  echo
  # Telegram displays underscores literally in code spans. Do not prefix them with backslashes.
  jq -r '.[] | (if .result == "success" then "🟢" else "🔴" end) +
    " `\(.output).\(.package)`" +
    (if .version == "" then "" else " `\(.version)`" end) +
    (if .result == "success" then "" else " " + .result end)' <<< "$report"
} | output message
