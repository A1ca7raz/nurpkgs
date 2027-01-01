#!/usr/bin/env bash
# Offline workflow regression tests. All Git writes target disposable local repositories.
set -euo pipefail
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export TMPDIR=$tmp RUNNER_TEMP=$tmp GITHUB_OUTPUT=$tmp/out GITHUB_STEP_SUMMARY=$tmp/summary
export GH_REPO=owner/repo PATH="$tmp/bin:$PATH"
mkdir -p "$tmp/bin" "$tmp/repo/.github"
cp -r .github/scripts .github/ci-config.json "$tmp/repo/.github/"
cp flake.lock "$tmp/repo/"
cd "$tmp/repo"
git init -q -b main
git config user.name test
git config user.email ci@example.org
git config commit.gpgsign false
echo 1 > version
git add .
git commit -qm initial

cat > "$tmp/bin/gh" <<'MOCK'
#!/usr/bin/env bash
set -eu
case "$1 $2" in
  "api --method")
    [[ "$*" == *"repos/owner/repo/pulls"* && "$*" == *"head=owner:update/flake/primary"* ]] || exit 2
    [[ $OPEN != error ]] || exit 1
    echo "$OPEN" ;;
  "pr list") cat "$TMPDIR/prs" ;;
  "pr view")
    jq --arg head "$PR_HEAD" '. + {state:"OPEN", headRefOid:$head}' "$TMPDIR/pr.json" ;;
  "pr edit")
    [[ ${FAIL_EDIT:-false} != true ]] || exit 1
    jq -n --arg title "$5" --arg body "$7" '{title:$title, body:$body}' > "$TMPDIR/pr.json"
    echo "$3" >> "$TMPDIR/edited" ;;
  *) exit 2 ;;
esac
MOCK
cat > "$tmp/bin/nix" <<'MOCK'
#!/usr/bin/env bash
set -eu
case "$1 $2" in
  'eval --json')
    case "$3" in
      *updater.x86_64-linux) echo '{"unit":["pkg"],"other":["other"]}' ;;
      *updater*) echo '["pkg"]' ;;
      *packages.*) cat drv.json ;;
      *) echo '{}' ;;
    esac ;;
  'eval --raw')
    if [[ $3 == *.drvPath ]]; then jq -r .pkg.path new/drv.json; else cat version; fi ;;
  'run '*)
    [[ -z ${GH_TOKEN:-} ]] || exit 5
    if [[ $2 == *broken* ]]; then touch leftover; exit 3; fi
    [[ ! -f leftover ]] || exit 4
    echo 2 > version ;;
  'flake update')
    echo "$*" >> "$TMPDIR/updates"
    if [[ ${CHANGE:-} == true ]]; then echo >> flake.lock; fi ;;
  *) exit 2 ;;
esac
MOCK
chmod +x "$tmp/bin/"*
scripts=.github/scripts
expect_failure() {
  if "$@" > "$tmp/expected-failure.log" 2>&1; then
    cat "$tmp/expected-failure.log"
    echo "Expected failure: $*" >&2
    exit 1
  fi
}

echo "Gate: open, closed, API failure"
OPEN='[{}]' "$scripts/update-gate.sh"
grep -qx skip=true "$GITHUB_OUTPUT"
OPEN='[]' "$scripts/update-gate.sh"
grep -qx skip=false "$GITHUB_OUTPUT"
OPEN=error expect_failure "$scripts/update-gate.sh"

echo "Primary lock updates: compatibility inputs only follow a real change"
"$scripts/update.sh" flake/primary
grep -qx changed=false "$GITHUB_OUTPUT"
[[ $(wc -l < "$tmp/updates") == 1 ]]
CHANGE=true "$scripts/update.sh" flake/primary
grep -qx changed=true "$GITHUB_OUTPUT"
grep -qx 'flake update llm-agents dsh-nix' "$tmp/updates"
git restore flake.lock

echo "Build detection: unchanged, changed, full, missing base and broken head"
mkdir old new broken
echo '{"pkg":{"path":"a","version":"1"},"old":{"path":"z"}}' > old/drv.json
echo '{"pkg":{"path":"a","version":"1"},"a.b":{"path":"b","version":"2"},"meta":{"path":null}}' > new/drv.json
[[ $("$scripts/drv-diff.sh" new new) == '[]' ]]
[[ $("$scripts/drv-diff.sh" old new) == '["packages.a.b"]' ]]
[[ $("$scripts/drv-diff.sh" broken new) == '["packages.a.b","packages.pkg"]' ]]
[[ $("$scripts/drv-diff.sh" unavailable new) == '["packages.a.b","packages.pkg"]' ]]
expect_failure "$scripts/drv-diff.sh" old broken
BASE=new HEAD=new FULL_BUILD=true "$scripts/detect.sh"
entries=$(sed -n 's/^entries=//p' "$GITHUB_OUTPUT")
jq -e 'length == 2 and all(.[]; .arch == "x86_64-linux") and
  .[0].package == "a.b" and .[0].version == "2" and .[0].drvPath == "b"' <<< "$entries" >/dev/null

echo "Cache keys: manual and matrix builds agree, only drvPath changes invalidate the key"
GITHUB_OUTPUT="$tmp/manual" INSTALLABLE='.#packages.x86_64-linux."pkg"' "$scripts/cache-key.sh"
echo >> flake.lock
GITHUB_OUTPUT="$tmp/matrix" DRV_PATH=$(jq -r '.[1].drvPath' <<< "$entries") "$scripts/cache-key.sh"
git restore flake.lock
cmp "$tmp/manual" "$tmp/matrix"
grep -Eq '^hash=[0-9a-f]{64}$' "$tmp/matrix"
GITHUB_OUTPUT="$tmp/changed" DRV_PATH=b "$scripts/cache-key.sh"
if cmp -s "$tmp/changed" "$tmp/matrix"; then exit 1; fi

echo "Notification: missing artifacts must be reported"
mkdir -p results/one
echo '{"output":"packages","package":"pkg","result":"success"}' > results/one/result.json
ENTRIES=$entries BUILD_RESULT=failure COMMIT_URL=test COMMIT_TS=2027-01-01 GITHUB_SHA=1234567 \
  GITHUB_SERVER_URL=test GITHUB_REPOSITORY=owner/repo GITHUB_RUN_ID=1 "$scripts/build-notification.sh"
grep -q '1/2 failed or missing' "$GITHUB_OUTPUT"
mv results/one/result.json results/
echo "Telegram: preserve underscores in package names and versions"
echo '{"output":"checks","package":"bundle_sops-nix","result":"success"}' > results/result.json
ENTRIES='[{"output":"checks","package":"bundle_sops-nix","version":"1_2"}]' BUILD_RESULT=success \
  COMMIT_URL=test COMMIT_TS=2027-01-01 GITHUB_SHA=1234567 GITHUB_SERVER_URL=test \
  GITHUB_REPOSITORY=owner/repo GITHUB_RUN_ID=1 "$scripts/build-notification.sh"
grep -q '1 built' "$GITHUB_OUTPUT"
grep -Fxq "🟢 \`checks.bundle_sops-nix\` \`1_2\`" "$GITHUB_OUTPUT"
mkdir status
echo 'primary PR: input_name' > status/entry.md
MODE=primary BOT_KEY='' "$scripts/notify.sh"
grep -Fxq 'primary PR: input_name' "$GITHUB_STEP_SUMMARY"
MODE=update EXPECTED=2 BOT_KEY='' GITHUB_SERVER_URL=test GITHUB_REPOSITORY=owner/repo GITHUB_RUN_ID=1 \
  "$scripts/notify.sh"
grep -q 'reports missing' "$GITHUB_STEP_SUMMARY"

echo "Branch classification: no change, source, primary and removed input"
cp old/drv.json drv.json
git add drv.json
git commit -qm base
BEFORE=HEAD "$scripts/sync-update-branches.sh" classify
grep -qx 'mode=' "$GITHUB_OUTPUT"
echo '{"pkg":{"path":"different"}}' > drv.json
git commit -qam changed
BEFORE=HEAD~1 "$scripts/sync-update-branches.sh" classify
grep -qx mode=source "$GITHUB_OUTPUT"
grep -qx unit "$GITHUB_OUTPUT"
jq '.nodes[.nodes.root.inputs.nixpkgs].locked.narHash = "changed"' flake.lock > "$tmp/lock"
cp "$tmp/lock" flake.lock
BEFORE=HEAD "$scripts/sync-update-branches.sh" classify
grep -qx mode=all "$GITHUB_OUTPUT"
git restore flake.lock
jq 'del(.nodes.root.inputs["dsh-nix"])' flake.lock > "$tmp/lock"
cp "$tmp/lock" flake.lock
git commit -qam removed
BEFORE=HEAD~1 GITHUB_OUTPUT="$tmp/removed" "$scripts/sync-update-branches.sh" classify
grep -qx mode=all "$tmp/removed"
mkdir -p "$RUNNER_TEMP/sync"
"$scripts/sync-update-branches.sh" prepare_one 3 update/flake/dsh-nix "$(git rev-parse HEAD~1)"
jq -e --arg main "$(git rev-parse HEAD)" '.commit == $main and .title == ""' "$RUNNER_TEMP/sync/3.json" >/dev/null
mv "$RUNNER_TEMP/sync/3.json" "$tmp/removed-plan"

echo "Updater failure, isolated sync and stale lease"
expect_failure "$scripts/update.sh" source/broken
git init -q --bare "$tmp/remote"
git remote add origin "$tmp/remote"
echo "Checkpoint: bootstrap, advance, stale checkout, rerun and non-main commit"
git push -q origin HEAD:refs/heads/main
[[ -z $("$scripts/checkpoint.sh" read) ]]
"$scripts/checkpoint.sh" advance
first=$(git rev-parse HEAD)
[[ $("$scripts/checkpoint.sh" read) == "$first" ]]
git commit -qm "no build changes" --allow-empty
expect_failure "$scripts/checkpoint.sh" advance
git push -q origin HEAD:refs/heads/main
[[ $("$scripts/drv-diff.sh" "$("$scripts/checkpoint.sh" read)" .) == '[]' ]]
"$scripts/checkpoint.sh" advance
latest=$(git rev-parse HEAD)
[[ $("$scripts/checkpoint.sh" read) == "$latest" ]]
git checkout -q --detach "$first"
[[ -z $("$scripts/checkpoint.sh" read) ]]
"$scripts/checkpoint.sh" advance
git update-ref -d refs/remotes/origin/ci/last-built
expect_failure "$scripts/checkpoint.sh" advance
[[ $(git --git-dir="$tmp/remote" rev-parse ci/last-built) == "$latest" ]]
git checkout -q main
git push -q origin HEAD:refs/heads/update/source/pkg
head=$(git rev-parse HEAD)
printf '1\tupdate/source/broken\t%s\n2\tupdate/source/pkg\t%s\n' "$head" "$head" > "$tmp/prs"
GH_TOKEN=read MODE=all expect_failure "$scripts/sync-update-branches.sh" prepare
echo "Failed PR edit after push must be recoverable without another push"
echo '{"title":"old","body":"old"}' > "$tmp/pr.json"
PR_HEAD=$head FAIL_EDIT=true expect_failure "$scripts/sync-update-branches.sh" publish
[[ $(git --git-dir="$tmp/remote" show update/source/pkg:version) == 2 ]]
[[ ! -e $tmp/edited ]]
published=$(git rev-parse origin/update/source/pkg)
printf '2\tupdate/source/pkg\t%s\n' "$published" > "$tmp/prs"
MODE=all "$scripts/sync-update-branches.sh" prepare
git remote set-url --push origin "$tmp/unreachable"
PR_HEAD=$head expect_failure "$scripts/sync-update-branches.sh" publish
grep -q 'head changed' "$tmp/expected-failure.log"
PR_HEAD=$published "$scripts/sync-update-branches.sh" publish
jq -e '.title == "pkg: 1 -> 2" and .body == "### Changelog of packages\n- **pkg**: 1 -> 2"' "$tmp/pr.json" >/dev/null
PR_HEAD=$published "$scripts/sync-update-branches.sh" publish
[[ $(cat "$tmp/edited") == 2 ]]
git remote set-url --push origin "$tmp/remote"

echo "Unknown PR head and stale lease"
expect_failure "$scripts/sync-update-branches.sh" prepare_one 4 update/source/pkg 1111111111111111111111111111111111111111
[[ ! -e $RUNNER_TEMP/sync/4.json ]]
GIT_COMMITTER_DATE="2000-01-01T00:00:00Z" "$scripts/sync-update-branches.sh" prepare_one 2 update/source/pkg "$head"
PR_HEAD=$head expect_failure "$scripts/sync-update-branches.sh" publish
grep -q "stale info" "$tmp/expected-failure.log"
[[ $(git worktree list | wc -l) == 1 ]]
echo "CI regression tests passed"
