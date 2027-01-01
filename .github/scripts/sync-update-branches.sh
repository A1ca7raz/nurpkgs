#!/usr/bin/env bash
set -euo pipefail
source .github/scripts/ci-lib.sh

classify() {
  local mode='' targets='' before after changed wt base_lock
  if [[ -z $BEFORE ]] || ! git cat-file -e "$BEFORE:flake.lock" 2>/dev/null; then
    mode=all
  else
    base_lock=$(mktemp)
    git show "$BEFORE:flake.lock" > "$base_lock"
    # Compare complete locked identities, not the display revisions used in PRs.
    mode=$(jq -r --slurpfile old "$base_lock" --slurpfile cfg .github/ci-config.json '
      def locked($name):
        .nodes[.root].inputs[$name] as $ref |
        if ($ref | type) == "string" then .nodes[$ref].locked else $ref end;
      . as $new |
      if any($cfg[0].primaryFlakeInputs[]; . as $name |
        ($new | locked($name)) != ($old[0] | locked($name)))
        or (($old[0].nodes[$old[0].root].inputs | keys) - ($new.nodes[$new.root].inputs | keys) | length > 0)
      then "all" else "" end' flake.lock)
    if [ -z "$mode" ] && ! git diff --quiet "$BEFORE" HEAD -- ':!flake.lock' ':!.github'; then
      wt=$(mktemp -d)
      git worktree add --detach "$wt" "$BEFORE" > /dev/null 2>&1
      if before=$(cd "$wt" && nix eval --json .#packages.x86_64-linux --apply \
        'builtins.mapAttrs (n: p: (builtins.tryEval p.drvPath).value)'); then
        after=$(nix eval --json .#packages.x86_64-linux --apply \
          'builtins.mapAttrs (n: p: (builtins.tryEval p.drvPath).value)')
        changed=$(jq -cn --argjson before "$before" --argjson after "$after" \
          '(($before | keys) + ($after | keys)) | unique | map(select($before[.] != $after[.]))')
        targets=$(nix eval --json .#updater.x86_64-linux --apply 'builtins.mapAttrs (n: u: u.packages)' |
          jq -r --argjson changed "$changed" \
            'to_entries[] | select(.value | any(. as $p | ($changed | index($p)) != null)) | .key')
        [ -z "$targets" ] || mode=source
      else
        mode=all
      fi
      git worktree remove --force "$wt"
    fi
  fi
  echo "mode=$mode" >> "$GITHUB_OUTPUT"
  output targets <<< "$targets"
}

# Run in a separate shell so a failed command aborts this branch alone.
prepare_one() {
  local number=$1 branch=$2 old_head=$3 rest type name before after old_tree new_tree
  rest=${branch#update/}
  type=${rest%%/*}
  name=${rest#*/}
  [[ $name =~ ^[a-zA-Z0-9_][a-zA-Z0-9_.+-]*$ ]] || return 1

  # The PR may have advanced between checkout and listing. Only replace a
  # commit that was actually available to this checkout for comparison.
  [[ $old_head =~ ^[0-9a-f]{40}$ ]]
  old_tree=$(git rev-parse --verify "$old_head^{tree}")
  wt=$(mktemp -d)
  git worktree add --detach "$wt" HEAD
  trap 'git worktree remove --force "$wt"' EXIT
  cd "$wt"
  before=$(mktemp)
  if [[ $type == flake ]]; then
    # A removed input or a change already incorporated into main retires
    # the lock-only PR by updating its branch to main with the same lease.
    git diff --quiet "HEAD...$old_head" -- . ':!flake.lock' || {
      echo "::error::Unexpected non-lock edits in PR #$number"
      exit 1
    }
    if [[ $name == primary ]] || jq -e --arg n "$name" '.nodes[.root].inputs[$n]' flake.lock >/dev/null; then
      update_lock "$name" "$before"
    fi
    git add flake.lock
  else
    after=$(mktemp)
    versions "$name" > "$before"
    nix run ".#updater.x86_64-linux.$name.script"
    versions "$name" > "$after"
    package_text "$name" "$before" "$after"
    git add -A
  fi

  local commit=
  if git diff --cached --quiet; then
    if [[ $type != flake ]]; then
      echo "::warning::No changes against main for $branch. Review PR #$number."
      return
    fi
    commit=$(git rev-parse HEAD)
    PR_TITLE=
    PR_BODY=
  else
    new_tree=$(git write-tree)
    if [[ $new_tree == "$old_tree" ]]; then
      # A previous push may have succeeded before the PR edit failed.
      commit=$old_head
    else
      git commit -m "$PR_TITLE"
      commit=$(git rev-parse HEAD)
    fi
  fi

  jq -n --arg branch "$branch" --arg old "$old_head" --arg commit "$commit" \
    --arg title "$PR_TITLE" --arg body "$PR_BODY" \
    '{branch:$branch, old:$old, commit:$commit, title:$title, body:$body}' \
    > "$RUNNER_TEMP/sync/$number.json"
}

prepare() {
  mkdir -p "$RUNNER_TEMP/sync"
  local prs number branch old_head failed=0
  prs=$(gh pr list --base main --limit 1000 --json number,headRefName,headRefOid,isCrossRepository \
    --jq '.[] | select(.isCrossRepository == false and (.headRefName | test("^update/(flake|source)/"))) |
      [.number,.headRefName,.headRefOid] | @tsv')
  [[ -n $prs ]] || { echo "No open update PRs."; return; }
  while IFS=$'\t' read -r number branch old_head; do
    # shellcheck disable=SC2153
    if [[ $MODE == source ]] && { [[ $branch != update/source/* ]] || ! grep -Fxq -- "${branch#update/source/}" <<< "$TARGETS"; }; then
      continue
    fi
    echo "=== Syncing $branch (PR #$number) ==="
    if ! env -u GH_TOKEN "$0" prepare_one "$number" "$branch" "$old_head" </dev/null; then
      echo "::error::Failed to sync PR #$number"
      failed=1
    fi
  done <<< "$prs"
  return "$failed"
}

# Only this step receives the write credential. No updater runs here.
publish_one() {
  local plan=$1 number branch old commit title body edit=no
  number=$(basename "$plan" .json)
  branch=$(jq -er .branch "$plan")
  old=$(jq -er .old "$plan")
  commit=$(jq -er .commit "$plan")
  title=$(jq -er .title "$plan")
  body=$(jq -er .body "$plan")
  [[ $number =~ ^[0-9]+$ && $branch =~ ^update/(flake|source)/[a-zA-Z0-9_][a-zA-Z0-9_.+-]*$ ]]
  [[ $old =~ ^[0-9a-f]{40}$ ]]
  [[ $commit =~ ^[0-9a-f]{40}$ ]]
  if [[ -n $title ]]; then
    # Metadata-only retries have no push lease, so check the live PR head.
    edit=$(gh pr view "$number" --json state,headRefOid,title,body |
      jq -er --arg old "$old" --arg title "$title" --arg body "$body" '
        if .state != "OPEN" or .headRefOid != $old then error("PR closed or head changed")
        elif .title == $title and ((.body // "") | gsub("\r\n"; "\n")) == $body then "no"
        else "yes" end')
  fi
  if [[ $commit != "$old" ]]; then
    git -c 'credential.helper=!gh auth git-credential' push \
      --force-with-lease="refs/heads/$branch:$old" origin "$commit:refs/heads/$branch"
  fi
  if [[ $edit == yes ]]; then
    gh pr edit "$number" --title "$title" --body "$body"
  fi
}

publish() {
  local plan failed=0
  shopt -s nullglob
  for plan in "$RUNNER_TEMP"/sync/*.json; do
    if ! "$0" publish_one "$plan"; then
      echo "::error::Failed to publish $(basename "$plan")"
      failed=1
    fi
  done
  return "$failed"
}

"$@"
