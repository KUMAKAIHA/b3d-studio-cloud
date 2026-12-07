# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 03:55 CST — backend proven end to end, front end blocked on one file

## Where this actually stands

Backend: done and measured. Front end: one known cause, a build is running for it.

    wasm run 47904739322  d23be6a  in progress  <- ships home-folder-sync.js
    202 + real Chromium:  backend PASS, GUI 37 canvases reachable on the OLD bundle
    211: not touched, waiting for approval as instructed

## Measured on 202, real browser, this session

| Check | Result | How |
|---|---|---|
| sign-in reaches agentd | is_login=1, user_id=682368263 | seeded session, one socket |
| identity reaches the page | {name:KUMAKAIHA, avatar:...} | agentd login_info |
| cloud REST | print_info -> rc=0 HTTP 200 | 2 real printers + access codes |
| cloud tasks | user_tasks -> total 137 | live API |
| GUI renders | **37 canvases** | Playwright, old bundle |
| no third-party in DOM | 0 helper-downloads | new bundle |
| slicing | 152 layers / 1.22 m / 3.69 g | earlier, unchanged |

## The three things that were not what they looked like

1. **0 or 2 canvases was a rate limit, not a crash.**
   The container ran an nginx config older than this repo, with rate=30r/s. The
   browser bursts dozens of requests at bambu/resources/web on load, got 429 for
   jQuery, and died with `$ is not defined`. Same bundle, only the limit changed:
   **2 -> 37 canvases**. The repo file already says rate=300r/s and 300 also reaches
   37, so nothing in the repo needed changing — the container was stale.

2. **can not find function bambu_network_* is benign.**
   The healthy 37-canvas bundle prints the identical wall of lines. The stub table is
   deliberately smaller than the plugin. Two investigations blamed these for failures
   they had nothing to do with.

3. **Playwright's headless shell has no JSPI.**
   WebAssembly.Suspending is not a constructor killed the app before the GUI could
   start. Chrome enables it; the headless shell does not. Fixed with
   --enable-features=WebAssemblyJSPI --js-flags=--experimental-wasm-jspi.
   Measured: Suspending undefined -> function.

## Why a CI bundle stopped at 2 canvases and a hand-built one did not

home-folder-sync.js (70 KB) was never in this repository. deploy/dev/inject-hfs.sh
pasted it into a running container, so only hand-built bundles had it. It keeps
/home/web_user in IndexedDB and must load before the slicer, non-async.

Commit d23be6a puts it in the bundle and injects it, and fails the package step if it
is absent, unrecognised, or if the bootstrap tag cannot be found. Audit before it
entered the tree: 0 http(s) URLs, 0 helper-downloads, and the account-sync branch only
runs when the page carries #b3d-door — otherwise it is pure IndexedDB.

## Rules learned the hard way, each of which cost real time

- http=0 in a plugin error means the request never left the box. It is not an
  upstream rejection. (The old note about a bad ticket being rejected in 4.29 s was a
  misread.)
- One socket = one forked session. A fresh connection per command creates a new
  session each time, which is why server_connected kept reading 0.
- docker cp into a running container does NOT survive a restart — the file is reset
  from the image layer. Use a bind mount.
- Text file busy: rename over the path, do not overwrite it.
- A canvas plateau at 1-2 is the loader working, not a crash. Wait for the healthy
  threshold instead of stopping at the first plateau.
- SSH by relative key path only: cd to the workspace first, then use
  ./.secrets/forxshell. Absolute paths fail authentication.

## Open

1. wasm run 47904739322 (d23be6a) — expect the bundle to carry hfs and reach 37.
2. Then: docker image, deploy to 202, Playwright acceptance with all checks green.
3. Then: report evidence and **wait for the user's approval before touching 211**.
4. get_user_nickname must stay absent from the export table (exporting it crashes the
   wasm at start-up). Acceptance: grep -c = 0.

## Verification

    cd /opt/b3d/pw && B3D_TARGET=https://192.168.100.202:8098/ node accept-web.mjs

Green means: authenticated, canvas >= 30 (37 healthy), account visible, 0
helper-downloads, 0 failed requests, 0 http >= 400, 0 page errors.

## The setup wizard, settled (2026-12-08 05:05)

Measured twice, same browser, reading what the program itself persists:

| Field | Web (202) | Desktop (same account) |
| --- | --- | --- |
| app keys | 118 | hundreds |
| models[] | **empty** | Bambu Lab A1, X2D, ... |
| app.machine | absent | 03919D542107920 |
| firstguide.finish | true | true |

The wizard is the "add your first printer" flow. A profile that has never had a
printer configured gets it on every visit, on the desktop too. It is not a defect,
and the handoff note that called it one is wrong.

Persistence itself works and is not the problem: first visit puts back 0 files,
then keeps 1 changed, and the next visit starts from that file.

Two things that are NOT the gate, both proven by experiment rather than reading:
- firstguide.finish - written, persisted, wizard still appeared.
- config_wizard_startup - a runtime flag; it does not exist in any config file.

So "keep the wizard from re-opening" is not a bug to fix. The real remaining gap is
that no printer profile exists in the web build yet, which is what the wizard is
asking for.

## Bundle pairings, measured (2026-12-08 06:10)

| js | wasm | canvases |
| --- | --- | --- |
| old | old | 37 (healthy) |
| new | old | 0 - LinkError Import #179 env glBufferSubData requires a callable |
| new | new (same build) | 1 |

The matched pair is broken too, so the last unpinned build produced an unusable
artifact regardless of assembly. Any bundle that reaches 0 canvases with that
LinkError is a js/wasm mismatch, not an app bug.

## 2026-12-08 07:40 - pinning upstream did NOT fix it (hypothesis disproven)

Build a34070d is the first artifact both pinned to b28a784 (what the working bundle
used) and carrying the CMake quoting fix. It published in 119 min. Deployed to 202,
measured in a real browser:

    2 canvases
    RuntimeError: null function or function signature mismatch
    at wasm-function[31591]:0x197525f
    at wasm-function[73126]:0x2ea2697
    at wasm-function[73141]:0x2ea8b52
    at wasm-function[43179]:0x1fbc0d2

Identical frames and offsets to the unpinned 1930b89 build. Same fault, not a similar
one. Upstream drift is NOT the cause.

The only commit of ours that changes code compiled INTO the wasm is 1930b89:
deploy/strip-home-helper.py replaces lines 218-783 of net-worker.js, a --pre-js baked
into bambustudio.js at compile time, with a shim keeping var B3DHelper. The crash is
inside an em-pthread worker, which is exactly where net-worker.js runs. Leading
hypothesis for the next experiment; not yet a conclusion.

Swapping the old js onto the new wasm still fails, so the fault is not isolated to one
side of the js/wasm pair.

202 restored to the last working bundle: 37 canvases, ALL PASS, but helper=1 (still
has the third-party URL). No artifact yet satisfies both conditions.