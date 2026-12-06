# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 02:45 CST

## MILESTONE 85: the boot-time fix proven by deleting what it fixes

Last round I wired `fix-site-refs.sh` into the entrypoint and verified it by looking
at the result it had already produced. That is not a test of the boot path — it is a
test of last round’s manual run.

So: delete the directory, restart, watch.

```
=== remove the filled directory to simulate a fresh bundle ===
  removed

=== restart with the new image ===
  ... nginx started

=== did the boot script recreate it? ===
[b3d] page refs: filled 4 file(s) into homepage/js
    globalapi.js
    home.js
    jquery-3.6.0.min.js
    json2.js

=== the device page deps over HTTP ===
  jquery-3.6.0.min.js          200
  json2.js                     200
  globalapi.js                 200
  home.js                      200

=== the script is in the image? ===
-rwxr-xr-x 1 root root 964 /usr/local/bin/b3d-fix-site-refs.sh
```

The log line is the important one: **"filled 4 file(s)"** proves the script ran at
boot and did the work, not that a previous manual copy happened to still be there.

### The distinction that keeps mattering

| Check | What it actually proves |
|---|---|
| the files are present | someone copied them at some point |
| the script exists in the image | the code was built in |
| **delete, restart, files return** | the mechanism works |

Only the third survives a container rebuild, which is the case that matters for a
bundle fetched from a Release.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done |
| official source transpiled | done |
| official closed plugin (server) | done, 10 commands |
| multi-account isolation | done, deployed |
| low memory | done, 66 MiB idle |
| CI -> Docker image | done, deployed |
| mount-free delivery | done, rehearsed |
| app pages | 13/13 serve, device deps self-healing at boot |
| login | ticket message shape verified by interception |
| **GUI drives the cloud path** | wasm run 47706049726 @ 97713d0 |

## Next
Bundle Release -> switch-to-release.sh -> accept-b3dcloud.sh must print READY.

## Blocked
A real ticket or a signed-in desktop config directory.