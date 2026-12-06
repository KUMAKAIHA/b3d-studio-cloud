# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 08:25 CST

## MILESTONE 20: the real cause of "no cloud symbols" found

### Root cause: anonymous namespace, not the build system

The patched stub defined all `b3d_cloud_*` functions **inside an anonymous
namespace** (lines 44–602 of `lan_printer_agent.cpp`). That gives them internal
linkage, so after inlining the optimiser saw no external user and dropped them —
taking their `agent_calls()` entries with them.

Proof, before the fix:

```
strings obj | grep b3d_cloud   ->  2   (names present as debug strings)
llvm-nm  obj | grep b3d_cloud  ->  0   (no symbols at all)
```

The `nm` reading of `0` was also misleading in a second way: **this object is a
wasm module, not an ELF**, so `nm` shows nothing at all (807 symbols invisible).
`llvm-nm` is the correct tool.

After adding `extern "C"` to each cloud function:

```
llvm-nm obj | grep " T b3d_cloud"  ->  31   all external
llvm-nm obj | grep __wrap_dlsym    ->   1
```

### Where the link stands

The relink now produces a wasm containing the cloud path:

```
bambustudio.wasm  111,326,498 bytes
cloud symbols in it: 29
```

It still stops in emcc's post-link emscript phase:

```
AssertionError: invoke_ functions exported but exceptions and longjmp are both disabled
```

That is emcc refusing to emit JS for a module whose C++ objects reference
`invoke_*` while this link runs with `-mllvm -wasm-use-legacy-eh`. Every attempt
to satisfy it by supplying `emscripten_longjmp` or `PNG_NO_SETJMP` fails in a
different place, because the invoke references come from other C++ objects in
`libslic3r_gui.a`, not from libpng.

**Conclusion: this is not a surgical-fix problem.** It is the reason `wasm.yml`
exists — a clean full build produces the whole toolchain consistently, including
the exception model. Local patching cannot substitute for it.

## Honest status of the objective

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | working (`https://192.168.100.211:8140/`) |
| official source transpiled | working (wasm GUI, 37 canvases) |
| official closed plugin, server side | working (10 commands, plugin's own replies) |
| multi-account isolation | working (separate process/dir/log per session) |
| low memory | working (~7 MB PSS/session, idle reaping) |
| CI -> Docker image | working (push -> ghcr -> pull -> run -> browser) |
| **GUI drives the cloud path** | **pending the CI bundle** |

The gap is exactly one artifact: a wasm built with the patched stub. `wasm.yml`
(34 min in) produces it. Until it lands, the app's own Device/login UI still hits
the empty stub table, while the protocol layer works.

## Next
Wait for `wasm.yml` -> `deploy-latest-release.sh` -> re-run the UI probe and
expect the `can not find function` lines to disappear.

## Blocked
Nothing external; the build is running. Human sign-in still needs a person.
