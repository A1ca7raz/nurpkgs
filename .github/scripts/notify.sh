#!/usr/bin/env bash
set -euo pipefail

# download-artifact may flatten a single artifact into the destination.
shopt -s nullglob
files=(status/*.md status/*/*.md)
msg=
case ${MODE:-message} in
  primary)
    if (( ${#files[@]} )); then msg=$(cat "${files[@]}"); fi ;;
  update)
    if (( ${#files[@]} )); then
      entries=$(sed '/: up to date$/d' "${files[@]}")
      # shellcheck disable=SC2016
      [ -z "$entries" ] || msg=$(printf '🔔 nurpkgs update needs review:\n\n```\n%s\n```' "$entries")
    fi ;;
  *) msg=${MESSAGE:-} ;;
esac

if [[ ${UPSTREAM_FAILED:-false} == true || ${#files[@]} -lt ${EXPECTED:-0} ]]; then
  msg="⚠️ [Workflow failed or reports missing]($GITHUB_SERVER_URL/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID)"$'\n'"$msg"
fi
if [[ -z $msg ]]; then
  echo "Nothing to review; skipping notification."
  exit 0
fi

printf '%s\n' "$msg" >> "$GITHUB_STEP_SUMMARY"
if [[ -n ${BOT_KEY:-} && -n ${RECEIVER_ID:-} ]]; then
  # Apprise 2.x escapes Telegram's legacy markdown.
  pip install "apprise<2"
  apprise -b "$msg" "tgram://$BOT_KEY/$RECEIVER_ID/?format=markdown&mdv=v1" || echo "::warning::Telegram delivery failed"
fi
