# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 17:55 CST

## MILESTONE 130: five login documents, four of them arguing for a route that does not exist

While the build runs, checked whether the documentation agrees with itself:

```
LOGIN.md              82 lines   no pointer to current guidance
LOGIN-LIMIT.md        91 lines   no pointer
LOGIN-PATH-B.md       64 lines   argues: hand the ticket to the app
LOGIN-VIABILITY.md    76 lines   no pointer
LOGIN-CORRECTION.md   79 lines   no pointer
HOW-TO-SIGN-IN.md     79 lines   says the in-app route is impossible
```

**`LOGIN-PATH-B.md` directly contradicted the current guidance**: "hand the ticket to
the app, not to our bridge". That position was formed before milestone 123, which
measured that the app cannot receive it — the only listener is bound to a webview that
cannot hold a cross-origin page.

Anyone reading these five files in order would have been sent down a route that has
been proven closed, with no indication that a later file says so.

### Fixed

| File | Change |
|---|---|
| `LOGIN-PATH-B.md` | retitled **SUPERSEDED**, with a block quote explaining what was measured and where to look now |
| `LOGIN.md`, `LOGIN-LIMIT.md`, `LOGIN-VIABILITY.md`, `LOGIN-CORRECTION.md` | status note at the top: investigation record, current instructions elsewhere |

```
all login docs now point at current guidance
  LOGIN.md            OK
  LOGIN-LIMIT.md      OK
  LOGIN-VIABILITY.md  OK
  LOGIN-CORRECTION.md OK
  LOGIN-PATH-B.md     OK
```

### Why this is not busywork

The whole project has been a sequence of correcting my own earlier conclusions. Each
correction produced a document. Without a way to retire a document, the record becomes a
pile of equally confident statements in different directions — and the next reader,
who may be me after a context reset, has no way to tell which is current except by
re-deriving it.

The code has tests and gates. The prose had nothing. Now the prose has a single entry
point and every superseded file says so.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable |
| official source transpiled | done |
| official closed plugin (server) | done |
| multi-account isolation | measured |
| low memory | 64.4 MiB idle |
| CI -> Docker image | green |
| first-call empty answer | fixed, before/after verified |
| login documentation | one entry point, five files marked |
| CI -> wasm bundle | run 47714180209 in progress (~18 min) |
| **GUI drives the cloud path** | waiting on the bundle |

## Next Action
Wait for the wasm run. Then switch-to-release and accept-b3dcloud.

## BLOCKED
A real ticket or a real account for a full sign-in.