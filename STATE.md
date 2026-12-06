# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 16:20 CST

## MILESTONE 126: verified the fix on a clean file — after two useless checks

The corrected regex needed proving. My first two attempts proved nothing:

| Attempt | Input | Why it was worthless |
|---|---|---|
| 1 | `/opt/b3dwork/.../CMakeLists.txt` on 202 | **already patched by the old script**, so it still had `""` |
| 2 | `python3 /opt/cmake-sync-patch.py /tmp/t.txt` | `/tmp/t.txt` was already patched too; the script printed `already patched` and returned |

Both times I read `ALL-PASS` and nearly accepted it. `ALL-PASS` from a script that did
nothing is not a pass.

### What actually worked

Stripped the injected argument back out to make a clean file, confirmed it was clean,
then applied the fixed script:

```
removed injection: 1 -> 0
clean segment:  lan-printer-link.js" "SHELL:--pre-js .../script-door/...
clean has double-double: False

after patch:    lan-printer-link.js" "SHELL:--pre-js .../b3d-cloud.js" "SHELL:--pre-js ...
```

Three arguments, each properly quoted, **no `""` anywhere**. This is the shape em++ needs.

### The build is running on the corrected script

`aaf23f2` was pushed before this verification, and the workflow checks out its own copy of
`cmake-sync-patch.py` from the repo. Since the fix was already committed then, the running
build uses the corrected regex. The verification above confirms that regex produces valid
arguments.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable |
| official source transpiled | done |
| official closed plugin (server) | done |
| multi-account isolation | done |
| low memory | 64.4 MiB idle |
| CI -> Docker image | green |
| pre-js patch | fixed, and **verified on a clean file** |
| CI -> wasm bundle | run 47714180209 in progress on the corrected script |
| login | in-app path impossible by construction; three alternatives documented |
| **GUI drives the cloud path** | waiting on the build |

## Next Action
Wait for the run. Build should link; Package should find its six files.

## BLOCKED
Real account sign-in; one human file-pick for slicing.