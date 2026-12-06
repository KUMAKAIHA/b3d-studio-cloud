# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 11:15 CST

## MILESTONE 107: my new smoke test failed a correct image — reproduced and fixed

CI went red on `0fa6921`, at the `Smoke test the image` step. Build and push had
**succeeded**; only my new assertions failed.

### Reproduced by hand instead of guessing

Ran the same three checks against the current image on the host:

```
=== check 1: nginx -t ===
  test is successful    rc=0
=== check 2: state stays running for 20s ===
  final state: running
=== check 3: the three endpoints ===
  /                      -> 403
  /bambustudio.wasm      -> 404
  /cloud-login/status    -> 200
```

### The mistake

The image **does not contain the GUI**. `bambustudio.wasm` and `index.html` arrive from
a Release asset or a bind mount — that is the whole point of the mount-free delivery
work. Asserting `/` and `/bambustudio.wasm` in a bare `docker run` fails on a perfectly
correct image.

I wrote the check by thinking "these are the important endpoints", not by asking "what
does this artefact actually contain".

### Fixed to assert what the image owns

```sh
for p in /cloud-login/status /healthz; do  ... must be 200
nf=$(curl -sk .../nothing-xyz);  must be 404      # 404s are real, not the app shell
```

Both values verified by hand first (`200`, `200`, `404`), then the workflow changed.
CI on `71c5774`: **success**.

### The pattern that keeps repeating

| round | check I wrote | why it was wrong |
|---|---|---|
| 14 | `try_files ... /index.html =404` | invalid directive placement |
| 101 | `if (!-S ...)` in nginx | no such test |
| 107 | assert `/` and wasm in a bare image | the image does not ship them |

All three are **a check whose wrongness was only visible by running it**. The habit that
works: run the new check against a known-good target before trusting it.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, healthy |
| official source transpiled | done |
| official closed plugin (server) | done |
| multi-account isolation | done |
| low memory | done |
| CI -> Docker image | **green again**, and the smoke test is correct now |
| mount-free delivery | done |
| documentation | accepted against itself, 16/16 |
| login | flow reaches the printer step |
| **GUI drives the cloud path** | wasm Build was at ~48 min |

## Next Action
Check the wasm run; on Release, `switch-to-release.sh` then `accept-b3dcloud.sh`.

## BLOCKED
Real account sign-in; one human file-pick for slicing.