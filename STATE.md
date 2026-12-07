# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-09 08:50 CST

## MILESTONE 150: the compatibility flag is a version check, not a capability check

Two rounds ago I recorded `m_networking_compatible` as "the best signal" for whether the
plugin works. Turned on the info log level (`?log=info`) and read it on the **stock** bundle:

```
compatibility lines: 5
  [GUI_App.cpp:2258 is_compatibility_version] m_networking_compatible=1
missing-symbol lines: 84
```

**The app says the plugin is compatible while 84 of its functions are absent.**

The reason is in the code that sets it (`GUI_App.cpp:2236`):

```cpp
if (network_ver.substr(0,8) == studio_ver.substr(0,8)) {
    m_networking_compatible = true;
    return true;
}
```

It compares **the first eight characters of the version string**. The plugin reports
`02.09.02.50` and the app is built against the same series, so the strings agree and the
flag goes true — regardless of whether a single function can be resolved.

### What this invalidates

My acceptance criterion from `docs/PLUGIN-VERDICT.md` — "check `m_networking_compatible=1`"
— **is worthless on its own**: it is 1 even on the broken bundle. It measures version
alignment, nothing more.

The signal that does discriminate remains the missing-symbol list, whose count is 84 with
the stock bundle and should drop to the never-implemented remainder with a patched one.
That check (`deploy/assert-stub-coverage.mjs`) is unaffected and is still the right gate.

### Why the log was invisible before

The console sink defaults to `warning` severity (`web_console_log.cpp:19`), and
`is_compatibility_version` logs at `info`. The port lets the page request a level with
`?log=info`, which writes it to `/home/web_user/.b3d-console-log` before start-up. That is
why an earlier round reported "the app did not state compatibility" — it was stated, five
times, and filtered away.

Recording both facts because the second one caused three rounds of not seeing a line that
was there all along.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable, 163 MB first load |
| full GUI, native HTML | wizard, plater, preview, slice |
| slicing works | 152 layers, 1.22 m, 10m37s |
| end-to-end UI script | reproducible |
| official closed plugin (server) | done, re-verified |
| multi-account isolation | measured |
| low memory | 52 MB idle |
| **acceptance signal** | **the flag is a version check; the symbol list is the real gate** |
| CI -> Docker image | green, hash asserted, gzip proven |
| CI -> wasm bundle | run started 00:34Z, ~11 min of ~90 |
| **GUI drives the cloud path** | waiting on the bundle |

## Next Action
Wait for the wasm run. Accept on the missing-symbol count, not the compatibility flag.

## BLOCKED
A real ticket or a real account for sign-in.