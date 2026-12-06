# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 15:35 CST

## MILESTONE 47: the webview infrastructure is live in the page

The last thing that could have made the login dialog silently invisible was a
missing webview host — `wxpage_wv_create` returns early with only a console.error
if `wxPageWeb.host(tlwId)` is null.

Measured in the real page (Chrome 158, production 8140):

```json
{"canvases":37, "iframes":9, "wvViews":9,
 "hasWxCall":true, "hasWxwvPostRun":true, "wxwvBridge":"function",
 "hasHandleStudio":"function", "hasB3DCloud":"undefined",
 "pageDivs":["main-window","progress-container","window-2","window-3",...],
 "divCount":41}
```

Read as:

| Observation | Meaning |
|---|---|
| `iframes: 9`, `wvViews: 9` | nine webviews already created and mounted |
| `wxCall`, `wxwvPostRun`, `wxwvBridge` present | the bridge machinery works |
| `pageDivs` include `window-2`, `window-3` | per-window hosts exist, so `wxpage_wv_create` will find one |
| `hasHandleStudio: function` | my injected bridge is registered on the main page |
| `hasB3DCloud: undefined` | **expected** — the deployed bundle is the stock stub, which has no `--pre-js` for the cloud bridge |

That last line is the remaining gap, and it is exactly what the build in flight
closes.

## Objective status

| Requirement | Status | Evidence |
|---|---|---|
| web BambuStudio on 211 | done | 13/13 app pages 200; 37 canvases |
| official source transpiled | done | wasm GUI |
| official closed plugin (server) | done | 10 commands, plugin's own replies |
| multi-account isolation | done | separate process/dir/log; ~7 MB PSS |
| low memory | done | idle reaped to 65 MiB |
| CI -> Docker image | done | ghcr image running |
| mount-free delivery | done | anonymous volume only |
| login transport + state | done | unix socket + /reset, verified |
| app pages served | done | all 13 verified |
| webview infrastructure | **done** | 9 views, hosts present |
| GUI drives the cloud path | waiting | needs B3DCloud in the bundle |

## Build

```
47701277429 @ bf1de89   Build running (~3 min in)
  packaging guard armed: a bundle without resources fails instead of publishing
```

## Next
Release -> `switch-to-release.sh` -> re-run this same probe; `hasB3DCloud` must flip
to `"function"`, and the `can not find function bambu_network_*` lines must be gone.

## Blocked
Human sign-in; sign-in page behind Cloudflare.
