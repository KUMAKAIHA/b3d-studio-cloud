# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-09 08:55 CST

## MILESTONE 151: the gate was right but not portable

`assert-stub-coverage.mjs` is the acceptance gate that survived milestone 150 (the
compatibility flag did not). Checked two things about it.

### Is the parse correct? Two independent counts agree

```
regex parse of the {name, ptr} table     61
grep -oE '\{"bambu_network_...' | sort -u | wc -l   61
```

So it reads the table as intended. And running it end to end reproduces the baseline:

```
VERDICT: FAIL - the app missed 16 symbol(s) the stub defines
  SHOULD HAVE IT: bambu_network_change_user
  SHOULD HAVE IT: bambu_network_send_message
  ...
```

### But three scripts had absolute paths baked in

```
assert-stub-coverage.mjs  C:/Users/Admin/Documents/.../b3dshot
                          C:/Users/Admin/Documents/.../lan_printer_agent.cpp
assert-plugin-verdict.mjs C:/Users/Admin/Documents/.../b3dshot
e2e-ui.mjs                C:/Users/Admin/Documents/.../b3dshot
```

They work on this machine and nowhere else. On any other checkout they fail with a path
error — which, for a verification script, is worse than failing silently: it looks like a
tooling problem rather than "you are not where I expected".

Now they derive from `import.meta.url`:

```js
const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = resolve(HERE, "..");
const OUT  = process.env.SHOT_DIR || resolve(REPO, "..", "b3dshot");
```

`SHOT_DIR` still overrides, so the screenshots can go elsewhere when wanted.

### Verified after the change

`node --check` passes on both, and the coverage run reproduces the same 16-symbol verdict.
Same answer, portable code.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable, 163 MB first load |
| full GUI, native HTML | wizard, plater, preview, slice |
| slicing works | 152 layers, 1.22 m, 10m37s |
| end-to-end UI script | reproducible, now path-independent |
| official closed plugin (server) | done, re-verified |
| multi-account isolation | measured |
| low memory | 52 MB idle |
| acceptance gate | symbol count; parse cross-checked; scripts portable |
| CI -> Docker image | green, hash asserted, gzip proven |
| CI -> wasm bundle | run started 00:34Z, ~14 min of ~90 |
| **GUI drives the cloud path** | waiting on the bundle |

## Next Action
Wait for the wasm run (~02:04Z).

## BLOCKED
A real ticket or a real account for sign-in.