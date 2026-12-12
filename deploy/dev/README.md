# deploy/dev — which scripts are live, and which are history

185 scripts accumulated here across this project's investigation. Most are one-off probes from a
particular failure: `relink-v3.sh`, `probe-png.sh`, `d2.sh`. They are kept because they document what was
tried, but nothing runs them.

This file exists so the next person (or the next session) does not have to grep to find out what is
actually wired. It is deliberately a list, not a cleanup: deleting 1.5 MB of history to make a directory
look tidier would lose the record of how each dead end was ruled out.

## Live — referenced by the workflow or by other tooling

| Script | Called from | Purpose |
|---|---|---|
| `release-to-202.sh` | run manually | fetch a Release, stage, verify, swap, accept in a real browser, roll back on failure |
| `syntax-check-bridge.sh` | manual | `g++ -fsyntax-only` with stub headers against the real slic3r tree, ~3 s |
| `check-211.sh` | manual | read-only inventory of the 211 host |

Gates that live in `deploy/` (not here) and DO run in CI:

| File | Step | Checks |
|---|---|---|
| `check-exports.cjs` | Check every wasm export has a C symbol | every `CLOUD_EXPORTS` entry has an `extern "C"` definition |
| `check-command-coverage.cjs` | Check every export has an agentd command | every export maps to a command agentd actually dispatches |
| `check-workflow-paths.cjs` | Check the workflow's own paths | no repo-relative path missing the `ours/` prefix |
| `check-decl-order.py` | Syntax-check the bridge step | no use-before-definition in the bridge |

## History — kept, not run

Everything else. If you are looking for how a specific problem was diagnosed, the filename usually says:
`relink*.sh` (nine attempts at the final link), `probe-*.sh` (introspection probes), `check-*.sh` (state
assertions from a particular moment), `deploy-*.sh` (superseded by `release-to-202.sh`).

## Two rules learned the hard way, recorded here because they are about these scripts

1. **A path in a CI step is not the path you tested.** Both checkouts use `path:`, so the repo is in
   `ours/` and the workspace root has no `deploy/`. Two full builds were lost to a missing prefix.
2. **A script that only prints OK is furniture.** Every gate above was verified by breaking it on purpose
   and confirming it exits non-zero. One of them was first tested through a pipe and reported `exit=0`
   while failing, because `node ... | tail` returns tail's status.
