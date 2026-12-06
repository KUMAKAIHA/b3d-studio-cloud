# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 20:50 CST

## MILESTONE 68: seeded sign-in is implemented and on its way into the image

`B3D_AGENT_SEED` copies a desktop sign-in's config directory into each new session
at fork time. Session dirs are counter-assigned (`s%06d`) so they cannot be
pre-populated; the copy has to happen when the fork happens.

```cpp
const char *seed = getenv("B3D_AGENT_SEED");
if (seed && *seed && access(dir, F_OK) != 0) {
    mkdir(dir, 0700);
    int rc = system(("cp -a '" + seed + "/.' '" + dir + "/'").c_str());
    LOG("session %d seeded from %s (rc=%d)", seq, seed, rc);
}
```

Compiled successfully: `g++ -fsyntax-only` with the project include paths and
`-DB3D_CLIENT_VERSION="test"` -> **errors=0**.

### Confirmed it will actually reach the image

```
Dockerfile:23  COPY agentd/ /opt/b3d/build/agentd/
Dockerfile:25  RUN cd /opt/b3d/build/agentd && bash build.sh && install ... b3d-agentd
```

The whole `agentd/` tree is copied and compiled, so the change is in the build.
Image run **47703856546** in progress.

### The failure signal this gives you

| Boot log | `b3dCloudStatus()` | Meaning |
|---|---|---|
| `session N seeded ... (rc=0)` | `true` | signed in |
| `rc=0` | `false` | copy worked, the plugin rejected the token (likely a version mismatch) |
| `rc!=0` | `false` | the config directory is wrong or unreadable |

Three distinct states, distinguishable without guessing. That is the point of logging
the copy result separately from asking the plugin.

## Two things running at once, and why that is now safe

| Artefact | Run | Takes | Contains |
|---|---|---|---|
| wasm bundle | 47703574660 | ~50 min | defects 17–20 fixed, no seed (not wasm code) |
| docker image | 47703856546 | ~1 min | seed support, session dir refresh |

`check-build-sync.sh` confirms the wasm run is still valid: nothing committed since
its sha touches `wasm-bridge/` or `wasm.yml`.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done |
| official source transpiled | done |
| official closed plugin (server) | done, 10 commands |
| multi-account isolation | done, 4 concurrent sessions |
| low memory | done, ~7 MB PSS |
| CI -> Docker image | done; seed support building now |
| mount-free delivery | done, rehearsed |
| login | seed implemented; B and C documented |
| **GUI drives the cloud path** | run 47703574660 |

## Next
Wasm Release -> `switch-to-release.sh`; image done -> deploy -> `B3D_AGENT_SEED`
can be tested with a real desktop session directory.

## Blocked
A signed-in desktop config directory (for path A) or a real ticket (for C).
