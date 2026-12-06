# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 09:35 CST

## MILESTONE 24: the CI patch itself was broken — caught by dry-running it

The workflow's CMake patch was an inline `python3 - <<'PY'` heredoc containing:

```python
marker = '--pre-js ${CMAKE_CURRENT_SOURCE_DIR}/printer-link/lan-printer-link.js'
```

Inside a YAML block scalar the `\$` survives into the shell, so Python received a
literal backslash before `$` and the marker never matched the real file. The step
would print "marker not found", **exit 0**, and the build would proceed with no
cloud bridge — a fourth silent failure stacked on the previous three.

### Caught by testing the patch instead of trusting it

`deploy/test-cmake-patch.py` reproduces both edits on a copy of the real
`CMakeLists.txt` and asserts the outcome. First run:

```
PASS  pre-js injected
PASS  LINK_DEPENDS injected
FAIL  b3d-cloud.js appears :: 0 occurrences
```

That contradiction (two PASS, zero occurrences) is what exposed the escaping bug.

### Rewritten to avoid `$` entirely

`deploy/cmake-sync-patch.py` matches on **path tails**, never on
`${CMAKE_CURRENT_SOURCE_DIR}`, so no shell layer can mangle it. Run against the
real file:

```
PASS  pre-js injected
PASS  LINK_DEPENDS injected
PASS  b3d-cloud.js appears :: 2x
PASS  pre-js before wrap flags
PASS  LINK_DEPENDS mentions it

RESULT: ALL-PASS
```

The workflow now calls that file instead of an inline heredoc.

## Four CI defects, one family: "I copied it, so it works"

| # | Defect | How it fails silently |
|---|---|---|
| 1 | built from pre-`extern "C"` tree | 0 cloud symbols in wasm |
| 2 | js copied, never `--pre-js` | page has no `B3DCloud` |
| 3 | no `LINK_DEPENDS` | edits to the bridge never relink |
| 4 | **heredoc ate `${...}`** | patch no-ops, step still exits 0 |

## Runs cancelled (each a 50-minute build)

| Run | sha | Missing |
|---|---|---|
| 47693779409 | bd857ea | extern "C" |
| 47697498313 | 5247039 | --pre-js |
| 47697631195 | 0156900 | LINK_DEPENDS |
| 47697743314 | 680a3de | tested patch file |
| **47697872372** | **f2e7690** | **all four present** |

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | working |
| official source transpiled | working |
| official closed plugin (server) | working, 10 commands |
| multi-account isolation | working |
| low memory | working, ~7 MB PSS/session |
| CI -> Docker image | working |
| GUI drives the cloud path | run 47697872372 in progress |

## Next
Run `47697872372` -> Release -> `bash /opt/accept-release.sh` must print
**READY** -> deploy -> UI probe clean.

## Blocked
Human sign-in.
