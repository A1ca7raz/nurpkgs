# CI redesign for per-unit updates and derivation-based builds

## Update scheduling

The weekly and manual primary workflow updates `primaryFlakeInputs` together.
When the lock changes, it also refreshes `compatibilityInputs` in the same
PR. These external packages follow our nixpkgs and may need upstream fixes
before the primary PR can pass. They remain eligible for independent updates.

Phase two runs after a same-repository primary PR merges, on manual dispatch,
or when phase one reports no change. The gate checks for an open primary PR
and stops on API errors. One PR per non-primary input or Updater goes to
`main` for manual review. The branch writers share a queued concurrency group.
The nested phase-two call runs under its parent's lock.

On main pushes, sync rebuilds selected open update branches from a clean
main worktree per PR. The expected head SHA protects against concurrent
edits. A failed refresh leaves other PRs eligible and fails the overall job.

## Builds and publication

The `pull_request` check evaluates the PR head. Primary PRs build every
derivation in packages, legacyPackages and checks on x86_64-linux. Other
PRs build added or changed drvPaths relative to the base. A missing or
unevaluable base selects all builds. Head evaluation errors fail the check.
The stable `pr-check` job accepts an empty matrix only after successful
detection and successful workflow tests, lint and flake evaluation.

Main builds compare against the last successful published SHA. Manual
main builds select all outputs. Cache keys include architecture, output,
package and lock hash, with a same-package fallback. Only main publication
receives a Cachix write token. Successful publication checkpoints the SHA
independently of artifact reporting and Telegram.

Run `make check-ci` with actionlint, ShellCheck, Git, Bash and jq available.
The offline tests use temporary repositories and stub Nix and GitHub calls.
Use `make check` for real flake evaluation.

To use the versions from the repository lock, run

```sh
nix shell --inputs-from . nixpkgs#actionlint nixpkgs#shellcheck nixpkgs#gnumake --command make check-ci
```

GitHub supports `concurrency.queue: max`. The repository limits the
actionlint 1.7.12 exception to this key in the three maintenance workflows.
Remove the exception when the pinned actionlint recognizes the key.
