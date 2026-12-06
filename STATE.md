# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 11:50 CST

## MILESTONE 109: the switch was proven to refuse, not just written to refuse

Ran `switch-to-release.sh` against a bundle that is genuinely NOT READY:

```
=== 1. acceptance on the bundle ===
  FAIL  b3d_cloud symbols (got 0, want >0)
  FAIL  B3DCloud defined (got 0, want >0)
  FAIL  socket path present (got 0, want >0)
  PASS  b3d_lan_incoming export (1)

RESULT: NOT READY (3 failed, 1 passed)
ABORT: bundle failed acceptance
production untouched.

real_rc=2
candidate started: 0        <- it never even tried
```

Four things established at once:

| Property | Evidence |
|---|---|
| acceptance failures stop the switch | `ABORT`, `real_rc=2` |
| it stops *before* doing anything | `candidate on` appears 0 times |
| production is genuinely untouched | `Up 9 minutes (healthy)`, `healthz=200` both before and after |
| the message says so | `production untouched.` |

The distinction matters: "the script has an `|| fail` on that line" is a reading of the
code; "it refused, exited 2, and never created a candidate" is a measurement.

### Why test the refusal of a tool you hope to use

This is the gate between a built artefact and the live site. If it silently continued
after a failed acceptance, the next bad bundle would go straight to production and I
would learn about it from a blank page. A gate nobody has watched close is a hypothesis.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, healthy |
| official source transpiled | done |
| official closed plugin (server) | done |
| multi-account isolation | done |
| low memory | done |
| CI -> Docker image | green |
| switch gate | **refusal measured**, not assumed |
| login | flow reaches the printer step |
| **GUI drives the cloud path** | wasm Build ~53 min, still running |

## Next Action
Wait for the wasm Release. Then the switch will run for real and, if the bundle is
READY, replace production on its own evidence.

## BLOCKED
Real account sign-in; one human file-pick for slicing.