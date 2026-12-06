# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 14:00 CST

## MILESTONE 117: the 202 fallback is not the shortcut I hoped for

Tried to resume the build on the 8-core host. Findings, in order:

### The existing objects are real but incomplete

```
libslic3r_gui objects      210 / 226      <- 93% done, genuinely useful
libslic3r core objects       0            <- needs a full compile
total .o on the host      9142, but only 13 MB
no build in progress      load average 0.18
```

So the tree holds a real partial build, and the previous run stopped partway through.

### Two things block a simple resume

| Blocker | Detail |
|---|---|
| `build.sh` orchestrates docker | line 61: `docker image inspect $IMAGE`; it must run on the host, not inside a container |
| it deletes the patch tree | line 69: `CMD="rm -rf /w/browser-port"; run` — a fresh copy each time, by design |

The second one matters: the patched `browser-port` I set up (CMakeLists 2x, stub 60x) would be
removed. The patches come from `ours/`, so they would be re-applied — but that means running
the whole source-prepare and compile chain, not just a relink.

### Conclusion

**This path is roughly as long as the CI build, not shorter.** The 210 GUI objects save
something, but `libslic3r` core at 0 means the bulk of the compile remains. Running it on 8
cores instead of 4 helps by maybe 2x, against the CI job having no timeout pressure yet.

I am not starting it. Two parallel full builds on the same host, one of which may be
competing for the same /opt/b3dcache, is a worse bet than letting the CI run finish — it is
at 61 minutes of an estimated 300+, with 289 minutes of timeout headroom left.

### What was still worth doing

The CMake patch on 202 is applied and verified (`ALL-PASS`, wrote the real file). If the CI
run does die at the timeout, that host is one `build.sh` invocation away from being useful,
and the invocation is now known: run it on the host, not in a container.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, healthy (stock bundle) |
| official source transpiled | done |
| official closed plugin (server) | done |
| multi-account isolation | done |
| low memory | done |
| CI -> Docker image | green |
| CI -> wasm bundle | Build 61 min, ~289 min timeout headroom |
| fallback on 202 | patched and understood; not faster, not started |
| login | flow reaches the printer step |
| **GUI drives the cloud path** | waiting on the CI build |

## Next Action
Let the CI run. Re-evaluate the fallback only if it approaches the timeout.

## BLOCKED
Real account sign-in; one human file-pick for slicing.