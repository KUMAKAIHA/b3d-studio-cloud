# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 12:05 CST

## MILESTONE 110: I invalidated a build I had just promised not to touch

Last round I wrote "do not touch wasm-bridge/ or wasm.yml until the build finishes".
This round I edited `wasm.yml` to turn three `grep -c` calls into assertions — a real
improvement, and exactly the thing I had said I would not do.

### What saved it was asking what the change touches

```
Build        started 21:48:38, running ~54 min
Overlay our wasm patches   completed  21:48:38   <- already past
my change  ed3f908  touches only the verification block
```

The overlay step had already run. Tightening a check that runs **before** Build cannot
change what Build produces. So the running build was fine — the tool calling it STALE
was the thing that was wrong.

### The tool was too blunt, in both directions

| Version | Behaviour | Problem |
|---|---|---|
| counted `wasm.yml` | flagged this build stale | false positive: verification edit |
| excluded `wasm.yml` | said SYNC | false negative: a packaging edit would go unnoticed |

Now it does both jobs: strict on `wasm-bridge/` (the actual source overlay), and an
advisory note when `wasm.yml` moved:

```
== wasm bundle ==
   SYNC: HEAD is ahead, but nothing in that range affects this artefact

NOTE: wasm.yml changed since that build. If the change touches the overlay or
      packaging steps the bundle differs; if it only tightens a check, it does not:
        ed3f908 test(ci): the overlay verification ...
```

That is the shape a gate should have when the distinction is genuinely ambiguous:
report the fact, do not decide for the reader.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, healthy |
| official source transpiled | done |
| official closed plugin (server) | done |
| multi-account isolation | done |
| low memory | done |
| CI -> Docker image | green |
| overlay verification | now asserts instead of counting |
| login | flow reaches the printer step |
| **GUI drives the cloud path** | Build ~54 min, still valid |

## Next Action
Wait for the wasm Release. Do not edit wasm.yml or wasm-bridge/ again.

## BLOCKED
Real account sign-in; one human file-pick for slicing.