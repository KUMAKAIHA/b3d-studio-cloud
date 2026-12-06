# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 12:35 CST

## MILESTONE 112: checked the packaging step against a real build output before it runs

The pipeline has never reached Package. Rather than wait to find out where it breaks,
checked its inputs against the build output that already exists on the build host:

```
=== all packaging inputs present locally? ===
  bambustudio.html       OK
  bambustudio.js         OK
  bambustudio.wasm       OK
  bambustudio.data       OK
  wxwebview-sw.js        OK
  resources/             OK
```

And the names match upstream's own output line:

```
# build.sh:20   Output: <out>/<program>.{html,js,wasm,data}, wxwebview-sw.js
# build.sh:193  echo "built: $W/bgui/$PROG.html"
```

So the six paths `wasm.yml` copies are the six paths a real build produces. Package
should not fail on a missing file.

### What this does NOT establish

It does not mean Package will succeed. What was checked is that its inputs exist with
the expected names in a build made by the same script — not that the CI environment
reaches the same state at the same moment, and not that the later steps (tarball,
release creation) are right. Those have never run either.

The distinction I want on record: **one specific failure mode is now ruled out; the
step as a whole is still unproven.**

### Risks that remain in Package, named

| Risk | Why it could still bite |
|---|---|
| `set -euo pipefail` | any unexpected non-zero in the chain aborts the step |
| `cp -r resources` on a 274 MB tree | disk in the runner (already tight enough to need a Free space step) |
| the `>= 10 pages` assertion | correct for our build, but this is its first real run |

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, healthy (stock bundle) |
| official source transpiled | done |
| official closed plugin (server) | done |
| multi-account isolation | done |
| low memory | done |
| CI -> Docker image | green |
| CI -> wasm bundle | never completed; packaging inputs verified this round |
| login | flow reaches the printer step |
| **GUI drives the cloud path** | Build ~56 min, still running |

## Next Action
Wait. If Package fails, the log line will now be a surprise rather than a path that
was never checked.

## BLOCKED
Real account sign-in; one human file-pick for slicing.