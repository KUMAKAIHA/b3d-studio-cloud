# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 16:55 CST

## MILESTONE 52: a single acceptance test, and it caught its own bug

`deploy/accept-b3dcloud.sh` gives one verdict on four independent checks:

```
asset sizes
  js   1204282
  wasm 64009438

CHECK 1  B3DCloud in bambustudio.js     : 0
CHECK 2  /cloud in bambustudio.js        : 0
CHECK 3  b3d_cloud strings in wasm       : 0
CHECK 4  login bridge served w/ notices  : 2

VERDICT: NOT-READY - stock stub or bridge missing
```

**That is the correct baseline, not a failure.** The deployed bundle is the stock
stub; the whole point of the build in flight is to change CHECK 1–3 to non-zero.
CHECK 4 = 2 confirms the login bridge updates did land, so the script is not
uniformly reporting zero.

### The bug it had first

The initial version fetched the wasm over HTTP with a 2 MB cap and reported
"no symbols". A 64 MB module can place its strings anywhere, so that check would
have **passed a correct bundle as broken**. Fixed by scanning the whole file on the
server instead of streaming a prefix.

Worth recording because it is the same class as the nginx `try_files` mistake:
the check itself was wrong, and a wrong check is worse than no check — it sends you
looking in the wrong place.

## Where the objective stands

| Requirement | Status | Evidence |
|---|---|---|
| web BambuStudio on 211 | done | 4/4 endpoints 200, 13/13 app pages |
| official source transpiled | done | wasm GUI, 37 canvases |
| official closed plugin (server) | done | 10 commands, plugin's own replies |
| multi-account isolation | done | process/dir/log per session |
| low memory | done | passive 0, active ~7 MB, idles back to 65 MiB |
| CI -> Docker image | done | ghcr image live on 8140 |
| mount-free delivery | done | anonymous volume only |
| login | documented: 3 paths, A recommended | LOGIN-LIMIT.md |
| **GUI drives the cloud path** | **the one open item** | needs CHECK 1–3 > 0 |

Everything except that last line is measured. That line depends on one artefact
which is compiling right now.

## Build

```
47701277429 @ bf1de89
  Overlay our wasm patches  success  21:03:29
  Build                     running  ~8 min
  packaging guard armed
```

## Next
Release -> `switch-to-release.sh` -> re-run `accept-b3dcloud.sh`; CHECK 1–3 must
be > 0 and the verdict READY.

## Blocked
Human sign-in (any of the three documented paths).
