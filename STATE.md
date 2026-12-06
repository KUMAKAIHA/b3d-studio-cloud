# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 21:25 CST

## MILESTONE 70: a double free, and the sync check earning its keep within minutes

### Defect 21

`page-extras.js:25` — `Module.wxCall` returns **false** for two different reasons:

```js
if (!running()) {
  if (opts.reply) return Promise.reject(...);
  return false;          // <- "the program is still loading", NOTHING was posted
}
```

My code treated every `false` as "posting failed, free the buffer". But when
`wxCall` succeeds it owns the buffer (`free:[0]`) and the worker frees it — so the
same code path could free a buffer the worker also frees.

Fixed by separating the two cases and by making readiness consult `wxRunning()`:

```js
if (typeof Module.wxRunning === 'function' && !Module.wxRunning()) return false;
...
var posted = Module.wxCall(...);
if (!posted) { Module._free(p); }   // only when nothing was posted
```

### The check caught me within three minutes

Committing that fix touched `wasm-bridge/`, which invalidated the in-flight wasm
build. `check-build-sync.sh` said so immediately:

```
== wasm bundle ==
   latest run: #47703574660  sha=17de565f3195
   STALE - these commits change its inputs:
     df2811b fix(bridge): wxCall returns false for 'still loading' ...
```

That is exactly the scenario it was written for. Cancelled and re-triggered on
`df2811b`: **47704074837**.

### Image deployed, seed support confirmed present

```
docker exec b3d-cloud strings /usr/local/bin/b3d-agentd | grep -c B3D_AGENT_SEED
-> 1
```

So path A now has working tooling on the running deployment. What it still needs is
a real signed-in desktop config directory.

## Defect count: 21

| class | count |
|---|---|
| build plumbing | 5 |
| wasm/page integration | 9 |
| server runtime | 2 |
| static serving | 2 |
| release gate | 1 |
| resource accounting | 1 |
| pre-js robustness | 1 |

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done |
| official source transpiled | done |
| official closed plugin (server) | done, 10 commands |
| multi-account isolation | done, 4 concurrent sessions |
| low memory | done, ~7 MB PSS |
| CI -> Docker image | done, seed support live |
| mount-free delivery | done, rehearsed |
| login | `B3D_AGENT_SEED` deployed and verified in the binary |
| **GUI drives the cloud path** | run 47704074837 @ df2811b |

## Next
Wasm Release -> `TAR=<asset> bash /opt/switch-to-release.sh` -> `accept-b3dcloud.sh`
must print READY.

## Blocked
A signed-in desktop config directory (path A) or a real ticket (path C).
