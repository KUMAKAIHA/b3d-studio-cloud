# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 11:45 CST

## MILESTONE 32: seventh defect — hand-rolled string marshalling

After fixing the call convention, I read the official bridge's `deliver()` in full
instead of assuming the rest matched:

```js
// lan-printer-link.js
const p = stringToNewUTF8(text);
if (!Module.wxCall || !Module.wxCall('_b3d_lan_incoming', [p], { free: [0] }))
    Module._free(p);
```

Mine did:

```js
var n = lengthBytesUTF8(s) + 1;
var p = _malloc(n);
stringToUTF8(s, p, n);
Module.wxCall(...); else _free(p);
```

`stringToNewUTF8` is this port's own convenience allocator (malloc + encode in one
step). The hand-rolled trio works in plain Emscripten, but it is not what this
build uses, and it leaves free ownership in the wrong place: the `free:[0]`
contract assumes the callee owns the buffer, so a manual path risks either a leak
or a double free.

Now byte-for-byte the same shape as the official file, including `Module._free`
rather than a bare `_free`.

### Pattern: when a neighbouring file does the same job, copy its shape

Two defects in two rounds (6 and 7) came from writing my own version of something
the adjacent file already does correctly. Both were invisible until read
side by side. Reading the neighbour is minutes; a wrong call convention costs a
50-minute build plus a browser session to observe nothing happening.

## Seven defects, all silent by default

| # | Defect | Failure mode |
|---|---|---|
| 1 | pre-`extern "C"` tree | 0 cloud symbols |
| 2 | js copied, no `--pre-js` | page has no `B3DCloud` |
| 3 | no `LINK_DEPENDS` | edits never relink |
| 4 | heredoc ate `${...}` | patch no-ops, exit 0 |
| 5 | edited a temp copy | ALL-PASS, file unchanged |
| 6 | `Module._fn()` vs `wxCall` | cloud events never arrive |
| 7 | hand-rolled UTF-8 marshalling | leak or double free |

## Runs

| Run | sha | Why |
|---|---|---|
| 47698865839 | 25a1f55 | cancelled: string marshalling differed |
| **47698977776** | **dddb20d** | building, seven fixes in |

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done |
| official source transpiled | done |
| official closed plugin (server) | done, 10 commands |
| multi-account isolation | done |
| low memory | done |
| CI -> Docker image | done |
| mount-free delivery | done |
| GUI drives the cloud path | waiting on run 47698977776 |

## Next
Release -> `switch-to-release.sh` (acceptance READY x4 -> boot on 8142 ->
verify -> replace production).

## Blocked
Human sign-in; sign-in page behind Cloudflare (docs/LOGIN.md).
