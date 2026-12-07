# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-09 09:05 CST

## MILESTONE 154: caching confirmed, and a wrong guess about Range corrected

Two properties of the delivery that matter to a user, neither previously measured:

## 1. The assets are cached for 30 days and marked immutable

```
bambustudio.data
  Cache-Control: public, max-age=2592000, immutable
  ETag: "6b15ac33-1719bb99"
  Last-Modified: 2026-12-06 18:40:51 GMT
```

So the 163 MB is a **first-visit** cost. A returning visitor revalidates with the ETag at
most, and `immutable` means the browser will not even ask within the lifetime. That is what
makes the size tolerable in practice.

## 2. Range requests still get the compressed bytes

I saw `Content-Range: bytes 0-1023/387562393` and guessed that a Range request bypassed
gzip — 387 MB being the uncompressed length. Measured instead:

```
with    Range: bytes=0-   size=149,308,569
without Range             size=149,308,569
```

Both 142 MB on the wire. **gzip applies either way**; the 387 MB figure in `Content-Range`
is the resource length in the header, not what crosses the socket.

Worth recording because the wrong reading would have led to a pointless nginx change.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable |
| full GUI, native HTML | wizard, plater, preview, slice |
| slicing works | 152 layers, 1.22 m, 10m37s |
| end-to-end UI script | reproducible, portable |
| official closed plugin (server) | done, re-verified |
| multi-account isolation | measured |
| low memory over 1.5 h | 1 process, 52 MB, unchanged |
| **first-load payload** | **163 MB, cached 30 days, immutable** |
| **gzip under Range** | **yes — 142 MB on the wire either way** |
| acceptance gate | symbol count, parse cross-checked |
| CI -> Docker image | green, hash asserted, gzip proven |
| CI -> wasm bundle | run started 00:34Z, ~18 min of ~90 |
| **GUI drives the cloud path** | waiting on the bundle |

## Next Action
Wait for the wasm run (~02:04Z).

## BLOCKED
A real ticket or a real account for sign-in.