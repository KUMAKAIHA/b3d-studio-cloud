# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-09 09:00 CST

## MILESTONE 152: space for the switch, and one piece of data that becomes orphaned

After `switch-to-release.sh`, production will fetch its GUI instead of reading
`/opt/b3d/www`. Checked what that means for disk and for the files left behind.

### Space

```
host disk              39G used / 15G free / 73%
current.tar.gz         250 MB compressed
unpacked site tree     706 MB
```

The unpack lands in the container writable layer, which lives on the same partition. 706 MB
against 15 GB free is comfortable; even with the old tree still present there is headroom.

### What becomes orphaned

```
/opt/b3d/www     706 MB   host mount, no longer read after the switch
/opt/b3d/rollback 250 MB  the previous bundle tarball, kept as a rollback
/opt/b3d/bundles/current.tar.gz 250 MB  the one being served
```

The 706 MB mount is the one to notice. It is not *lost* — it is still the fallback if a
future container is started with the mount again — but nothing reads it after the switch, so
it is 706 MB of stale copy that can silently drift out of date (it will still hold the pre-
switch GUI while the bundle moves on).

**Not deleting it.** Two reasons: it is the only working copy if the fetched-bundle path
turns out to be broken, and 15 GB free means there is no pressure to reclaim it. Removing it
is a decision for after the switch has been verified, not before.

### What I will check right after the swap

| Check | Why |
|---|---|
| `[b3d] fetching site bundle from ...` in the logs | confirms the container is in mode B, not silently still on a mount |
| the 8-path probe already in the switch script | catches a failed fetch before promotion |
| `/opt/b3d/www` on the host unchanged | if it changed, something is still mounting it |

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable, 163 MB first load |
| full GUI, native HTML | wizard, plater, preview, slice |
| slicing works | 152 layers, 1.22 m, 10m37s |
| end-to-end UI script | reproducible, portable |
| official closed plugin (server) | done, re-verified |
| multi-account isolation | measured |
| low memory | 52 MB idle |
| acceptance gate | symbol count, parse cross-checked |
| CI -> Docker image | green, hash asserted, gzip proven |
| **disk for the switch** | **15 GB free; 706 MB unpack fits** |
| CI -> wasm bundle | run started 00:34Z, ~16 min of ~90 |
| **GUI drives the cloud path** | waiting on the bundle |

## Next Action
Wait for the wasm run (~02:04Z).

## BLOCKED
A real ticket or a real account for sign-in.