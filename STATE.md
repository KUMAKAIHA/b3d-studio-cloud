# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-09 08:45 CST

## MILESTONE 148: the deployment tooling on 211 matches the repo, verified by hash

Before a release lands is the wrong time to discover that the scripts on the server are old.
Compared all three:

```
                       repo                                                              deployed
accept-release.sh      d78ad2f4...8609ceb0                                              d78ad2f4...8609ceb0
switch-to-release.sh   fd599137...35beea526e                                              fd599137...35beea526e
accept-b3dcloud.sh     ca6913c4...8504bf029b                                              ca6913c4...8504bf029b
```

All identical, so the acceptance criteria that will judge the incoming bundle are the ones
in the repository — including the four-file check added in milestone 108 and the tightened
file list.

### Resources

```
candidate port 8142   free
disk                  40G used / 14G free / 74%
bundle server          /opt/bundle-server.sh present (1341 bytes)
```

### So the sequence is ready, not improvised

```
download the release asset
switch-to-release.sh     acceptance -> publish -> candidate on 8142 -> 8 paths -> swap
assert-stub-coverage     expect 16 -> 0 owned symbols missing
e2e-ui                   expect a sliced plate
```

Each of those four already exists and has been exercised individually; what has not happened
is all four against a bundle that contains the stub.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable, 163 MB first load |
| full GUI, native HTML | wizard, plater, preview, slice |
| slicing works | 152 layers, 1.22 m, 10m37s |
| end-to-end UI script | reproducible |
| official closed plugin (server) | done, ticket callback verified |
| multi-account isolation | measured |
| low memory | 52 MB idle |
| CI -> Docker image | green, hash asserted, gzip proven present |
| **deployment tooling** | **in sync with the repo, port free, disk fine** |
| CI -> wasm bundle | run started 00:34Z, ~3 min of ~90 |
| **GUI drives the cloud path** | waiting on the bundle |

## Next Action
Wait for the wasm run.

## BLOCKED
A real ticket or a real account for sign-in.