# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 10:25 CST

## The overlay step passed for the first time

```
Set up job               success
Free disk space          success
checkout (slicers.wasm)  success
checkout (this repo)     success
Overlay our wasm patches success   <-- the step that failed five ways
Build                    in progress
```

Every previous run died before or at this step, or would have produced a bundle
with no cloud path. The patch now verifiably lands in the tree CMake reads.

## Acceptance upgraded to check three layers, not one

Checking only "wasm has b3d_cloud symbols" would still let a bundle through that
defines the C++ side but never ships the page bridge — defect 2 exactly.

`deploy/accept-release.sh` now asserts:

| # | Check | Why |
|---|---|---|
| 1 | `b3d_cloud` symbols in the wasm | C++ side patched |
| 2 | `B3DCloud` in the emitted JS | page bridge actually pre-js'd |
| 3 | `/cloud` in the JS | bridge points at the gateway |
| 4 | `b3d_lan_incoming` export | entry point reachable |

Baseline against the stock bundle: **NOT READY (3 failed, 1 passed)** — correct.

### Small bug fixed while testing it

`grep -c` prints `0` **and** exits 1, so `$(grep -c ... || echo 0)` produced a
two-line `"0\n0"` and the comparison printed `got 0\n0`. Normalised to a single
integer before comparing.

## TLS documented, not hand-waved

`docs/TLS.md` records the measured facts: identical headers give
`crossOriginIsolated=false` over http and `true` over https, so HTTPS is a
security-context requirement rather than a preference. The shipped certificate is
correct for the IP (`-checkip 192.168.100.211` matches, SAN includes it, valid to
2036) but self-signed, so visitors see one warning. Four ways out are listed,
cheapest first, plus the exact volume mounts to substitute a real cert.

## Current production (unchanged and healthy)

```
b3d-cloud  Up (healthy)
/ 200   /bambustudio.wasm 200   /cloud-login/status 200   /healthz 200
```

## Next
`Build` -> `Package` -> `Publish Release` -> `switch-to-release.sh`:
acceptance must print **READY (4 checks passed)**, then it boots the new
container on 8142, verifies it, and only then replaces production.

## Blocked
Human sign-in.
