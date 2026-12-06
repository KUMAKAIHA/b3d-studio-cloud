# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 13:05 CST

## MILESTONE 114: the build log would have hidden the failure I most need to read

```sh
bash build.sh bambu "$RUNNER_TEMP/w" "$JOBS" 2>&1 | tail -200
```

That pipes the entire multi-hour build through `tail -200`. On failure, everything
except the last 200 lines is **gone** — and a compiler error early in the run is exactly
what a first-ever failure would be. The log would have shown the tail of whatever it
managed to get through, with the cause deleted.

### Now

```sh
set -o pipefail
bash build.sh ... 2>&1 | tee /tmp/build.log | tail -200
rc=${PIPESTATUS[0]}
if [ "$rc" != "0" ]; then
    grep -nE "error:|Error [0-9]|FAILED|undefined reference" /tmp/build.log | head -40
    tail -60 /tmp/build.log
    exit "$rc"
fi
```

Full log kept, live tail still visible, and on failure the **first** errors are
printed rather than the last ones. `pipefail` matters: without it the pipeline exit
code is `tail`'s, which is always 0.

### A check on my own change

`check-build-sync.sh` correctly reports `SYNC` and lists this as a wasm.yml change, so
I asked whether it alters the artefact: it does not change what a successful build
produces, and it only changes behaviour on failure. The running build is unaffected.

That is the distinction the tool was taught last round, and it is the first time it
was useful in practice rather than in theory.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, healthy (stock bundle) |
| official source transpiled | done |
| official closed plugin (server) | done |
| multi-account isolation | done |
| low memory | done |
| CI -> Docker image | green |
| CI -> wasm bundle | never completed; its failure log will now be readable |
| login | flow reaches the printer step |
| **GUI drives the cloud path** | Build 58 min, still running |

## Next Action
Wait. If Build fails, the first errors are in the log instead of truncated away.

## BLOCKED
Real account sign-in; one human file-pick for slicing.