# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-09 12:35 CST

## MILESTONE 157: the bundle had been wrong all along, and only the switch could reveal it

Switching production from a host mount to a fetched bundle exposed three defects that the
mount had been hiding. All three are now fixed and verified on production.

### 1. The wasm bundle cannot start: a symbol nothing calls crashed it

After the switch the GUI came up nearly blank - 2 canvases instead of 36, the wizard never
appeared, every wx.postMessage silently dropped. The console had exactly one real line:

```
Uncaught (in promise) RuntimeError: function signature mismatch
```

Isolated by swapping **only** `.wasm` and `.js` between the two builds on the same running
container:

| build | wizard | commands | canvases |
|---|---|---|---|
| Dec 6 18:40 (mount) | ok / ok / ok | `{"sent":true}` | **36** |
| Dec 7 02:31 (bundle) | null x6 | `null` | **2** |

`comm` on the symbol sets showed the entire delta was one name:

```
only in new: bambu_network_get_user_nickname
old 128 symbols, new 129
```

`grep -rn get_user_nickname` over the whole BambuStudio tree returns **nothing** - the app
never calls it. A symbol with no caller broke the app because exporting it changed the
module in a way the runtime rejects. Removed; the table is back to 60 entries.

### 2. The pthread worker pair was never packaged

```
t-isolation.html   1248 bytes   missing from every bundle built before today
t-worker.js         153 bytes   missing from every bundle built before today
```

Emscripten emits them next to index.html; the packaging step copied `resources` and
`favicon.ico` and skipped these. They were present in production only because the host mount
had them. Now copied from the build output, and acceptance refuses a bundle without them.

### 3. switch-to-release.sh published on the wrong port

`docker rename` does not change a port mapping. The candidate ran on 8142, was renamed to
`b3d-cloud`, and every final check on 8140 returned `000` - an outage that stayed hidden
because the old container had already been removed. The swap now re-creates the container on
`$PORT` and waits for health before discarding the parked one.

A second defect in the same script: `PORT=8140` leaked into `bundle-server.sh`, which read it
through its own `PORT` default and tried to bind 8140 beside the running container. Now passed
explicitly as `PORT=$SRV`.

### Current production

```
/                        200
/healthz                 200
/cloud-login/status      200
/t-isolation.html        200
/testmodel/cube20.stl    200

b3d-cloud    Up (healthy)   8140 -> 8100, site from the bundle
b3d-bundles  Up            8903
```

The UI test on production now reports the full wizard (`ok` x6), both commands accepted, and
**36 canvases**.

## What this cost, and why

The bundle path had been "verified" many times - acceptance passed, 8 paths returned 200, the
wasm contained 130 stub symbols. None of those look at whether the app *starts*. The first
observation that could tell the difference was the canvas count, and it only became available
after the switch was already live. **A smoke test that never renders the app cannot catch a
bundle that does not render.**

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, **now from the bundle, no host mount** |
| full GUI, native HTML | wizard ok, 36 canvases, verified on production |
| slicing | not re-run since the switch (previous: 152 layers) |
| official closed plugin | 60-entry stub, agentd runs it |
| multi-account isolation | mechanism measured; two signed-in sessions not observed |
| low memory | 52 MB idle |
| first-load payload | 163 MB, cached 30 days immutable |
| CI -> Docker image | green |
| CI -> wasm bundle | **needs a rebuild with the fixed stub** |
| sign-in | blocked on a real account |

## OPERATING RULE (set by the user, 2026-12-09)

**211 is the deployment target only. Tests run on GitHub (CI) or on 202.**

What this changes about my recent practice, stated plainly:

| I did | Why it was wrong |
|---|---|
| started a comparison container on 211 (:8194) to A/B the two bundles | that is a test on the production host |
| ran repeated `docker exec` probes inside the production container | turns production into a lab |
| copied the old wasm over the live site to isolate the crash | temporarily served an unintended build to users |

The last one did find the root cause in one step, and I would do the same experiment again -
but on 202. From here:

- **CI**: anything a workflow can assert (bundle contents, symbols, worker pair, gzip, image)
- **202**: renders, canvas counts, slicing, container A/B - it already builds the wasm
- **211**: only the final `docker run` of an accepted image, plus read-only health checks

## Next Action
Trigger the wasm rebuild so the published bundle carries the fixed stub and the worker pair;
then re-run slicing on production.

## BLOCKED
A real ticket or a real account for sign-in.