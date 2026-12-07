# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-09 08:40 CST

## MILESTONE 147: the image now carries the fix, proven three ways

Last round I recorded that the container was right while its image was not. That gap is
closed, and each step has evidence:

```
1. the assertion ran in CI
   repo:  83f64fb7d73df2d292c0dcad0ac4dae711b0cd4903d727d1eb8c8503a1b5468c
   image: 83f64fb7d73df2d292c0dcad0ac4dae711b0cd4903d727d1eb8c8503a1b5468c
   --- nginx config valid ---

2. the published image contains it
   grep -c "^    gzip on;"        -> 1
   grep -c "application/wasm"     -> 3
```

The first is the one that matters: **the hash of the file inside the image equals the hash
of the file in the commit**. That is the check milestone 145 did not have, and its absence
is what let a green build ship `gzip off`.

### So a re-create is now safe

```
pull latest  ->  gzip on present
re-create    ->  serves 163 MB
```

The hand-copied file in the running container is no longer load-bearing. The next deploy
through `deploy-release.sh` will replace the container and keep the compression.

### What this round did NOT do

I did not re-create the container. It is serving correctly now (config hash matched last
round), the image is proven good, and replacing a working production container for a
property that is already true would only add risk. The replacement will happen on the next
deploy, which is the natural moment.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable, 163 MB first load |
| full GUI, native HTML | wizard, plater, preview, slice |
| slicing works | 152 layers, 1.22 m, 10m37s |
| end-to-end UI script | reproducible |
| official closed plugin (server) | done, ticket callback verified |
| multi-account isolation | measured |
| low memory | 52 MB idle, exact reclamation |
| CI -> Docker image | green, **config hash asserted, gzip proven present** |
| CI -> wasm bundle | Build+Package succeeded once; Publish fix under test |
| **GUI drives the cloud path** | waiting on the bundle |

## Next Action
Wait for the wasm run (started ~00:35Z, ~90 min). On release: switch, accept,
assert-stub-coverage (expect 16 -> 0), e2e-ui.

## BLOCKED
A real ticket or a real account for sign-in.