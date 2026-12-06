# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 16:35 CST

## MILESTONE 127: the word ALL-PASS was hardcoded

The patch script ended with:

```python
print("RESULT:", "ALL-PASS")
sys.exit(0)
```

Every check accumulates into a variable `ok`, and the variable was **never read**. The
script could fail all seven checks and still print `ALL-PASS`, exit 0, and let CI proceed
to a build that would fail twenty minutes later with a link error that pointed at
CMakeLists.

This is the same sentence I wrote two rounds ago — "ALL-PASS from a script that did
nothing is not a pass" — and it turns out that was literally true in the code.

### Now

```python
if ok:
    print("RESULT: ALL-PASS"); sys.exit(0)
print("RESULT: FAILED - at least one check did not pass"); sys.exit(1)
```

Verified both paths on the host:

```
bad input       rc=1   RESULT: HAS-FAILURES (file left untouched)
clean input     rc=0   RESULT: ALL-PASS
```

Before the fix both inputs returned 0 and said ALL-PASS.

## Defect count: 38

### The family this belongs to

| Defect | Shape |
|---|---|
| nginx `/healthz` always 200 | reports success regardless of state |
| callback setters return 0 without storing | reports success without acting |
| `build.sh ... \| tail -200` swallows exit code | step reports success when it failed |
| `cmake-sync-patch.py` hardcoded ALL-PASS | **reports success literally unconditionally** |
| entrypoint warned and continued on a missing bundle | reports healthy while serving nothing |

Five instances of one idea: **a success signal that is not derived from the thing it
claims to describe**. They are cheap to write, they look fine in logs, and each one
cost rounds to find because the symptom appears somewhere else entirely.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable |
| official source transpiled | done |
| official closed plugin (server) | done |
| multi-account isolation | done |
| low memory | 64.4 MiB idle |
| CI -> Docker image | green |
| pre-js patch | regex fixed, verified on a clean file |
| patch script exit code | fixed; both paths verified |
| CI -> wasm bundle | run 47714180209 queued |
| login | in-app path impossible by construction; alternatives documented |
| **GUI drives the cloud path** | waiting on the build |

## Next Action
Wait for the run. If it fails now, the failure will be real rather than hidden.

## BLOCKED
Real account sign-in; one human file-pick for slicing.