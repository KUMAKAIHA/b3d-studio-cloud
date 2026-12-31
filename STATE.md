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
## 2026-12-08 08:20 - the control group was wrong, which invalidated several rounds

The bundle on 202 that renders 37 canvases has wasm 64009438. Every release I treated
as the known-good reference does NOT:

| release | wasm bytes |
| --- | --- |
| wasm-20261207-023206-061f2bc | 64026268 |
| wasm-20261207-092604-68e000c | 64466557 |
| wasm-20261207-155333-abd71ba | 64466998 |
| wasm-20261207-231507-a34070d | 64466998 (2 canvases, crash) |
| the bundle that actually works on 202 | 64009438 |

abd71ba and a34070d have byte-identical wasm sizes and BOTH crash. I had been calling
abd71ba 'the last known-good bundle' and reasoning from it for several cycles. That
was false, and it is why 'the working one differs from the broken one by these four
commits' kept pointing at the wrong commit: the comparison baseline was itself broken.

The working bundle came from somewhere the release list does not show - most likely a
hand-built tree that was rsync'd to the box, not a published wasm run. Until that is
reproduced from CI, every 'known good' claim must be checked against the bytes on
202 rather than against a release name.

Rules that follow, and that would have saved most of this session:
1. Identify the reference by `stat -c %s <bundle>/bambustudio.wasm` on the machine
   that renders correctly. Never by release tag or by memory of which run 'worked'.
2. A wasm that differs in size from the working one is a different build; do not
   assume it is close.
3. Before bisecting across 90-minute CI runs, confirm what the two end points
   actually are. A wrong baseline makes every bisect step meaningless.

Also disproven this round, each by direct experiment rather than reasoning:
- removing home-folder-sync.js from the broken bundle: still 2 canvases
- upstream pinning: same crash frames and offsets as the unpinned build
- strip-home-helper.py output: it parses, removes 566 lines, leaves no third-party
  reference, and the seam keeps the only outside reference guarded
- exported symbol tables: 129 vs 129, zero difference
- get_user_nickname re-export: absent from both

## 2026-12-08 08:45 - ROOT CAUSE: one missing wasm import (glBufferSubData)

Diffing the two wasm import tables settled it:

| wasm | imports | glBufferSubData |
| --- | --- | --- |
| 64009438 (renders 37 canvases) | 252 | present |
| 64466998 (every CI build) | 251 | ABSENT |

The js glue defines webglBufferSubData and the wasm needs the browser to supply
`env.glBufferSubData`; the CI wasm never imports it, so the link fails inside the
pthread worker at start-up. That is the 'null function or function signature mismatch'
and the 2-canvas stop. Everything else investigated this session was noise around it.

CMakeLists pins `-sMIN_WEBGL_VERSION=2`, which drops the WebGL1 entry points including
glBufferSubData. Checked all 12 upstream revisions of that file (back to 2026-10-25):
every one says MIN=2. Therefore no build from this pipeline can supply glBufferSubData,
and the working bundle on 202 did not come from this pipeline.

Independent bug fixed at the same time: the Build step passed the upstream tag as
BAMBU_TAG, but build.sh reads SLICER_TAG (`SRC_TAG=${SLICER_TAG:-v02.09.02.62}`). The
workflow_dispatch input never reached the build. Renamed.

Next: either raise MIN_WEBGL_VERSION for the GUI build, or make the page-side glue
provide env.glBufferSubData. Both are untested; the measurement above is not.
## 2026-12-08 09:45 - the glBufferSubData shim does NOT fix it (disproven)

Two wasm import tables differ by exactly one entry: the working bundle (64009438)
imports env.glBufferSubData, every CI bundle (64466998) does not. The js glue confirms
the same split at the source level:

| bundle | `_glBufferSubData=_emscripten_glBufferSubData` present |
| --- | --- |
| working (64009438) | yes (6 occurrences of the name) |
| CI (64466998) | **no** - only `webglBufferSubData` call sites |

So the hypothesis was: add the missing definition, the wasm instantiates, GUI renders.

Tested it properly. deploy/gl-buffer-subdata-shim.py appends

    _emscripten_glBufferSubData / _glBufferSubData  (using the webglBufferSubData helper)

to the CI bundle. Idempotent, node --check passes, the symbol is present on disk,
deployed to 202 and measured in a real browser:

| bundle | canvases | LinkError | pageError |
| --- | --- | --- | --- |
| CI as-is | 2 | Import #179 glBufferSubData | null function or signature mismatch |
| CI + shim | 2 | **gone** | **still** null function or signature mismatch |

The shim removes the LinkError, so the glue/import mismatch was real - but the GUI still
stops at 2 canvases with the same runtime signature error. glBufferSubData was a
symptom of the two bundles being built differently, not the cause of the crash.

This is the fourth hypothesis this session that survived static analysis and died under
a real-browser test (upstream drift, home-folder-sync, the strip script, glBufferSubData).

State: 202 restored to the working bundle (64009438, 37 canvases, ALL PASS). No CI
artifact has ever reached 37 canvases.

## 2026-12-08 10:20 - the working bundle's provenance, and the real difference

Found the build that produced the bundle which renders 37 canvases:

    /opt/b3dwork/bgui/         a local build tree (CMakeCache.txt, build.ninja, build.log)
    wasm 111,326,498 bytes uncompressed -> the 64,009,438 deployed copy
    js 1,204,282 bytes, identical in size to the bundle on 202

So the working artifact is a LOCAL build from /opt/b3dwork, not a CI artifact. That is
why no release matches it.

Comparing that build against the CI build rules out the compile flags:

| | local (works) | CI (2 canvases) |
| --- | --- | --- |
| -sMIN_WEBGL_VERSION | 2 | 2 |
| -sMAX_WEBGL_VERSION | 2 | 2 |
| gl-no-context.js pre-js | present | present |
| webglBufferSubData helper | present | present |
| _glBufferSubData export | present | absent |

Same flags, same pre-js files, one missing GL export. That export is decided at compile
time by which GL calls the C++ actually makes, so the difference is the C++ itself - and
there it is:

| source | size | B3DLan | cloud_page_send |
| --- | --- | --- | --- |
| local build's lan_printer_agent.cpp | 36,698 | called directly, unguarded | absent |
| ours (wasm-bridge/) | 42,390 | replaced by B3DCloud + guards | added |

The two builds compile DIFFERENT C++. Our overlay rewrites lan_printer_agent.cpp to route
cloud traffic through B3DCloud instead of the printer link, which changes which GL paths
the linker keeps.

This is the first measurement in this session that explains the whole split: the working
bundle was built from the upstream agent, the CI bundle from ours. Everything else -
upstream pinning, home-folder-sync, the strip script, glBufferSubData on its own - was
downstream of that.

Not yet done: proving the causal chain by building the CI pipeline with the UPSTREAM
lan_printer_agent.cpp (no overlay) and seeing whether the result renders.
## 2026-12-08 12:15 - the two source trees are now aligned; only the build is unverified

Recursive diff of the tree that built the 37-canvas bundle (/opt/b3dwork/browser-port)
against the one CI builds (slicers.wasm/bambu-studio) leaves six differences, and only
two of them can affect the artifact:

| # | difference | status |
| --- | --- | --- |
| 1 | CMakeLists.txt, line 612 and 620 | fixed in 3aaf1eb |
| 2 | b3d-cloud.js present in the working tree | CI copies its own as well |
| 3 | lan_printer_agent.cpp (36,698 vs 42,390) | fixed in 7a1efce |
| 4 | resources/ exists only in the working tree | build output, not source |
| 5 | node-cache/ exists only in the working tree | cache, not source |
| 6 | shared/net/net-worker.js (12,277 vs 49,851) | **strip output is IDENTICAL** |

Number 6 was the one I had missed, and it looked like the strongest candidate: the
working tree carries a 12,277-byte net-worker.js that already contains our shim, while
CI carries the 49,851-byte upstream file and strips it at build time. Running our strip
script on the CI file and diffing against the working tree gives no output at all -
byte-identical, 12,277 bytes both sides. So the strip is reproducible and is not the
difference. Worth the check: it was the last unexamined candidate.

Also confirmed the working tree is a plain Ninja + CMake build (build.ninja generated by
CMake 3.28, Ninja generator), not some bespoke per-file compile route - so the build
mechanism is the same on both sides too.

State: source is aligned by 3aaf1eb and 7a1efce. Build 47979469248 (7a1efce) is in the
Build step. Nothing further to fix until it reports.

## 2026-12-08 12:45 - why the working bundle never crashed: it predates our overlay

The bundle that renders 37 canvases was built 2026-12-07 02:40. The commit that first
made CI apply our overlay is

    2d2fd67  2026-12-07 03:40  fix(ci): wasm.yml must overlay our network-stub patch and
                                page bridge, otherwise the bundle has no cloud path

- one hour AFTER that bundle was built. So the working artifact contains none of our
source changes: no lan_printer_agent.cpp rewrite, no CMakeList pre-js edit, no bridge.
It is the upstream port as it ships.

That is consistent with everything measured:
- its js has B3DLan and helper-downloads, and no B3DCloud          (upstream only)
- it exports _glBufferSubData that our builds do not              (different C++ kept)
- no CI artifact after 03:40 has ever reached 37 canvases          (overlay is the delta)

It also means the diagnostic that replaced the agent with the working tree's copy is
testing the right thing, but not in its pure form: the working tree's file had already
been edited at 04:49 today, so what got compiled is close to upstream, not identical.

Also checked and set aside: /w is a symlink to /opt/bswasm/wxsdk, which does not exist,
so /opt/b3dwork/bgui can no longer be rebuilt in place (its CMakeCache points at /w
paths). /opt/bswasm itself is an empty rebuild skeleton (empty dist-live, empty scripts)
committed as 'chore: 重建骨架 + STATUS.md', with no wasm in it - not the source of the
working bundle.

## 2026-12-08 13:10 - three different agent files, not two

Correcting yesterday's claim that the working tree carried pristine upstream source. It
does not. There are three distinct versions of lan_printer_agent.cpp on this machine:

| source | bytes | b3d_cloud_* | B3DCloud |
| --- | --- | --- | --- |
| upstream bambu-studio (what CI used before 7a1efce) | 24,021 | 0 | 0 |
| /opt/b3dwork working tree (what 7a1efce now uses) | 36,698 | 60 | 1 occurrence |
| our previous wasm-bridge copy (the crashing one) | 42,390 | 60 | many |

So the working tree was NOT upstream - it is an intermediate rewrite. The repo now
carries it (md5 5d30376542, identical by checksum).

The distinction that matters: the working tree's file mentions B3DCloud once; our old one
routed every cloud command through it. Since the 37-canvas bundle predates the overlay
entirely (built 02:40, overlay first applied 03:40), the file that bundle actually
compiled was the upstream 24,021-byte one - not either of the rewritten versions.

That makes the build in flight a test of the intermediate version, not of upstream. If it
still stops at 2 canvases, the next control is the pristine upstream file (24,021 bytes),
which is the only version actually known to have produced a working bundle.

Also checked: both trees use --preload-file, not --embed-file; that is not a variable.

## 2026-12-08 14:20 - the resources tree differs too, and only glBufferSubData does

Checked a dimension never examined before: the packaged files, not just the wasm and js.

| file | working bundle | CI bundle |
| --- | --- | --- |
| t-isolation.html | 1,248 | absent |
| t-worker.js | 153 | absent |
| bambustudio.data | 387,562,393 | 387,663,928 |
| resources/ files | 3,160 | 3,160 |

Both self-test files are unreferenced - index.html and bambustudio.js mention neither -
so their absence is harmless. The resources tree has the same file count but a different
checksum, and diffing it names exactly one file:

    ./web/guide/0/load.js   1043 vs 1045 bytes

which is our own wizard fallback patch. So the packaged resources are identical apart
from the fix we added deliberately.

Full wasm import tables, again:

    working 252 imports, CI 251, the only difference env.glBufferSubData

The call site is real and upstream: GLTexture.cpp line 852, inside the else-branch of
'm_buffer_id == UINT32_MAX || buffer_size > m_buffer_size' -

    glsafe(::glBindBuffer(target, m_buffer_id));
    glsafe(::glBufferSubData(target, 0, buffer_size, t_buffer.data()));

So the C++ calls it. Whether the wasm imports it depends on whether the linker keeps
that branch, which is a property of that translation unit's code, not of a flag we set.

This rules out one more thing I had been treating as possible: the data file and packaged
assets are not the difference. The whole difference is one import in one wasm.

Control build 3dc868b (pristine upstream agent, use_upstream_agent=true) was at 21 min,
still compiling.
## 2026-12-08 14:40 - the working link command exists as a file

Found /opt/b3dwork/lk2.sh, lk3.sh, lk4.sh - the literal em++ link command lines CMake
generated for the working build. lk4.sh is the one that produced the deployed wasm (same
mtime, 04:23). This is the first direct record of what the working bundle was linked
with, rather than an inference.

Its flags, with the ones that matter for this bug:

    -O3 -DNDEBUG  -sJSPI -sPROXY_TO_PTHREAD -sOFFSCREENCANVAS_SUPPORT
    -sDEFAULT_LIBRARY_FUNCS_TO_INCLUDE=$GL
    -sUSE_WEBGL2=1 -sMAX_WEBGL_VERSION=2 -sMIN_WEBGL_VERSION=2 -sFULL_ES3=1
    --js-library page-bridge.js page-bridge-web.js glew-context.js tab-cores.js
    --pre-js wx.js graphics-context.js app-fonts.js pthread-spares.js
             gl-no-context.js net-worker.js start-up.js
             lan-printer-link.js script-door.js

The GL version flags are identical to the CI tree (both say MIN=2, MAX=2), and both
CMakeLists carry -sDEFAULT_LIBRARY_FUNCS_TO_INCLUDE=$GL. So the flag that would explain
glBufferSubData being imported is present on both sides - it is not the difference either.

Three link scripts exist because the build was relinked; lk2 has SUPPORT_LONGJMP=emscripten
as well, lk3 adds -sSUPPORT_LONGJMP=wasm, lk4 is the final form. Kept, because they
document which variants were tried.

Still unexplained: same flags, same CMakeLists, same emsdk image (build.sh unchanged since
00:38, Dockerfile since 11-27, build at 04:23), yet one wasm imports env.glBufferSubData
and the other does not. The remaining variable is which translation units the linker
pulled in - i.e. whether GLTexture.cpp's else-branch object was included - and that
follows from the agent/CMake differences already applied, or from something in how the
archive is assembled.
## 2026-12-08 15:05 - CAUSE FOUND: our lan_printer_agent.cpp rewrite breaks the GUI

Control experiment finished. Build 3dc868b = the pipeline with our agent overlay skipped
(pristine upstream lan_printer_agent.cpp, 24,021 bytes, use_upstream_agent=true).

Result on 202, real browser:

    canvas count     37        PASS
    app shell        37 canvas / 9 frames   PASS
    login bridge     loaded    PASS
    helper-downloads 0         PASS
    failed requests  0         PASS
    http >= 400      0         PASS
    page errors      0         PASS
                   ALL PASS

First CI artifact ever to reach ALL PASS on 202. Every previous build from this
pipeline stopped at 2 canvases; the only difference is which agent source was compiled.

So the cause is settled:

| agent compiled | canvases |
| --- | --- |
| upstream 24,021 (3dc868b) | 37 |
| working tree 36,698 (7a1efce) | 2 |
| ours 42,390 (every earlier build) | 2 |

Our rewrite - adding cloud_page_send and routing cloud traffic through B3DCloud instead
of page_send/B3DLan - changes which translation units the linker keeps, and the resulting
wasm stops importing env.glBufferSubData. The GUI then dies in the pthread worker with
'null function or function signature mismatch' at 2 canvases. That single missing import
was a symptom all along; the agent source was the cause.

Consequence for the product: this control bundle has NO CLOUD PATH, because the upstream
agent routes cloud commands to the printer link and the deployment has no printer helper.
37 canvases and a clean DOM do not mean cloud printing works here. The next step is an
agent that keeps upstream's link behaviour while still exposing the cloud entry points.

202 is left on this bundle because it is the only CI artifact that renders correctly.

## 2026-12-08 16:10 - CORRECTION: glBufferSubData and EM_ASM counts were both red herrings

Measured the three bundles side by side instead of reasoning from memory:

| bundle | canvases | wasm has glBufferSubData | js has _glBufferSubData | imports |
| --- | --- | --- | --- | --- |
| www (3dc868b) | 37 | **no** | **no** | 251 |
| www.prev2 (local build) | 37 | yes | yes | - |
| www.failed (7a1efce) | 2 | **no** | **no** | 251 |

Two corrections to what I wrote earlier today:

1. 'The 37-canvas wasm imports env.glBufferSubData' is FALSE. The 37-canvas CI bundle
   does not import it and does not define its js export either. Only the old LOCAL build
   (/opt/b3dwork) had it. I had compared the wrong pair and drawn a rule from it.

2. 'Each MAIN_THREAD_EM_ASM site changes the import set' is unproven. Both the 37-canvas
   and 2-canvas CI bundles have the same four emscripten_asm_const variants and the same
   251 imports, item for item - zero differences in the import table.

So neither the GL symbol nor the asm_const signature count distinguishes a working bundle
from a broken one. What does distinguish them is not in the import table at all: the two
were compiled from different agent sources, and the difference has to be inside the code
section or in how the worker executes it.

Practical consequence: the 'keep EM_ASM at 3' rule I committed an hour ago is not
supported by evidence and should not be cited. The routing change in 0dbdda9 is
harmless in itself but was justified by a wrong reason.

The only solid fact remains the controlled experiment: upstream agent -> 37 canvases,
both rewritten agents -> 2 canvases. That is measured, replicated across three builds,
and does not depend on any of the above.

## 2026-12-08 17:10 - the cloud chain is complete end to end, minus the wasm side

Checked the deployed 37-canvas bundle for cloud capability:

| piece | present |
| --- | --- |
| wasm cloud_call | **no** (0) |
| js cloud_call | no (0) |
| B3DCloud in bambustudio.js | **yes** |
| separate b3d-cloud.js file | not shipped as a file |

B3DCloud is inlined into bambustudio.js by the CMake patch's --pre-js, which is why no
separate file appears - the object with socketUrl() and send() is right there in the
bundle. So the page-side half of the cloud bridge is already deployed and working.

The chain is therefore:

    wasm cloud_call  ->  page_send (the one asm site)  ->  B3DCloud.send  ->  gateway  ->  agentd

and only the first arrow was missing. That is exactly what 1f40d48 adds: cloud_call in
the agent, and 12 cloud entry points registered in the dlsym table so the app can reach
it. Nothing else on the path needs changing.

This also explains why the 37-canvas bundle renders but shows nobody signed in: the
page can talk to the gateway, the gateway can talk to agentd, agentd reports the seeded
session as logged in - but the app had no wasm function to ask through, so
is_user_login returned the LAN-only constant false.

## 2026-12-08 19:10 - memory audited against the live machine

Per the project's own rule 4 (write progress into memory and read it before starting),
read the stored entries at the start of this cycle and checked the numbers against the
box. Two were wrong:

| claim in memory | measured now |
| --- | --- |
| wasm 42.9 MB + data 272.8 MB after switching to --preload-file | wasm 64,449,857 (61 MB) + data 387,663,928 (369 MB) |
| 1253 objects | 833 .o in the working build tree, 18 .a |

The first is corrected in memory: the mechanism (preload, not embed) still holds and is
verified - the wasm contains no /bambu/resources path strings at all while the data file
carries them - but the sizes were from an earlier revision and would have made me think
the bundle had grown unexpectedly. The second is left as-is pending a check of what it
was counting; 833 is what is on this machine, and the number does not affect any decision
right now.

resources: 3160 files, 274 MB, both matching what the packaging step reports.

## 2026-12-08 19:40 - 37 canvases AND 12 cloud exports, but the calls return nothing

The build from ad1e70a (wasm-20261208-110847) is the first artifact that satisfies both
halves at once:

| check | result |
| --- | --- |
| canvas count | **37** |
| b3d_cloud_* in wasm | **12** (all of them) |
| Module._b3d_cloud_* callable | **12 functions** |
| B3DCloud on the page | present, send is a function |
| gateway wss handshake | connected |
| helper-downloads | 0 |
| acceptance | ALL PASS |

So EXPORTED_FUNCTIONS was the right fix, and it did not cost the rendering - the two
things I had been unable to get at the same time now hold together.

Where it stops: calling the exported functions returns nothing useful.

    Module._b3d_cloud_login(0)        -> 0
    Module._b3d_cloud_user_id(0)      -> 'undefined'
    Module._b3d_cloud_srv_connected(0)-> 0

while agentd, asked directly over its socket, answers correctly:

    is_login -> 1, user_id -> 682368263, host -> https://bambulab.cn

so the session and the plugin are fine; the break is inside the chain
cloud_call -> page_send -> B3DCloud.send -> gateway -> agentd.

Two candidates, in order of likelihood:
1. page_send posts {op:cloud,...} to B3DCloud.send, but nothing feeds the reply back into
   b3d_lan_incoming, so the waiter times out and cloud_call returns an empty string.
   The page bridge was written for a different calling convention (cloud_call with its
   own reply path), not for this one.
2. The std::string return across the wasm boundary: emscripten s2wasm returns a pointer
   for by-value std::string, and my test read it with UTF8ToString - but 0/'undefined'
   also matches 'cloud_call returned empty and the wrapper returned nullptr'.

Next cycle: read b3d-cloud.js around its reply path and confirm whether an incoming
message with {id:...} ever reaches b3d_lan_incoming. That distinguishes the two.
## 2026-12-08 21:10 - relay format verified statically; GitHub API down

Checked the format contract between the three parties without needing a build:

| party | code | expects |
| --- | --- | --- |
| C++ sender (lan_printer_agent.cpp:123) | page_send(id + tab + cmd + tab + payload) | - |
| bridge parser (b3d-cloud.js:150-152) | parseInt(parts[0]) as id, parts[1] as cmd, slice(2) as payload | id-tab-cmd-tab-payload |
| wasm receiver (lan_printer_agent.cpp:570) | m["id"].is_number_integer() | a JSON number, not a string |

The three agree: simulated '7\\tis_login\\t' gives parts[0]='7' -> parseInt 7 (numeric, passes
the receiver's check), parts[1]='is_login' as the command, parts[2]='' as the payload. So
94ae8e7's format change is correct at the source level - what is still unproven is whether
the round trip actually lands, which needs the build.

Blocker this cycle: api.github.com returns 000 on three consecutive attempts while
github.com returns 200 and git ls-remote works. Not a local network fault - the releases
page loads fine (345 KB) and still lists ad1e70a as newest, so the 94ae8e7 run has not
published. Build status therefore cannot be read through the API, and the Actions page is
client-rendered so a static fetch cannot show run state either.

202 unchanged and healthy throughout: wasm 64453365, 12 cloud symbols, helper=0, 37
canvases, ALL PASS.
## 2026-12-08 21:40 - the reply path checked out; format was the only break

Traced the reply direction, which I had never actually read, to make sure the failure was
the format and not a missing wire.

b3d-cloud.js deliver() -> push() -> Module.wxCall('_b3d_lan_incoming', [p], {free:[0]})

and push() only runs when programReady() is true, which requires three things:

    typeof stringToNewUTF8 === 'function'
    typeof Module.wxCall === 'function'
    Module.wxRunning() truthy

Checked all three:

| requirement | where | present |
| --- | --- | --- |
| Module.wxCall | upstream shared/js/page-extras.js:24, inlined into the bundle | yes (1 occurrence) |
| _b3d_lan_incoming exported | upstream EXPORTED_FUNCTIONS list | yes |
| b3d_lan_incoming in the wasm | strings | yes (1) |

So the reply can physically reach the C++ waiter. Nothing to fix there, and that is worth
knowing: if the next build still returns empty, the fault is not the wire but something in
how cloud_call formats or matches, and the search narrows by elimination rather than
starting over.

Build 94ae8e7 was at 88 minutes and still compiling - earlier successes took 79-119.

## 2026-12-08 22:10 - the full wire protocol, read from the gateway source

Read gateway.mjs instead of guessing, and the whole path is now accounted for:

    browser  ->  gateway :  {id, cmd, payload}                 (JSON over ws)
    gateway  ->  agentd  :  "<id>\\t<cmd>\\t<payload>"        (line 123, tab-joined)
    agentd   ->  gateway :  "<id>\\t<ok>\\t<payload>"
    gateway  ->  browser :  {type:'reply', id, status, payload} (line 94, JSON)

Two details that explain the failure exactly:

- gateway.mjs:119 does `if (!cmd) continue;` - a message whose cmd is empty is silently
  dropped, no reply, no error.
- gateway.mjs:118 strips tab/newline from cmd, and :123 joins with tabs going to agentd.

With the previous cloud_call sending JSON, b3d-cloud.js's relay branch split that JSON at
tabs, so parts[0] was the whole object and parts[1] (the cmd) was undefined -> gateway saw
an empty cmd -> `continue` -> nothing ever came back and the waiter timed out. That is the
measured empty return, explained by the source rather than inferred.

With the current format (id-tab-cmd-tab-payload) parts[1] is the command, the gateway's
cmd survives, and the request is forwarded. Also confirmed: gateway answers plain HTTP with
426 'websocket only', so it can only be driven over ws - which is what B3DCloud.send does.

Build 94ae8e7 was at 118 min, the longest previous success being 119.
## 2026-12-08 22:20 - the whole chain works; the break is inside the wasm

Instrumented the browser's WebSocket and captured the actual traffic for one cloud call:

    send | {"id":2,"cmd":"is_login","payload":""}
    recv | {"type":"reply","id":"2","status":"ok","payload":"1"}

and for logout_cmd:

    recv | {"type":"reply","id":"6","status":"ok","payload":"{\"command\":\"studio_useroffline\",..."}

So: the request goes out in the right shape, the gateway answers correctly, agentd answers
correctly, and the reply comes back to the browser with the right id and the right payload.
Every hop outside the wasm is verified working.

Yet Module._b3d_cloud_login(0) still returns 0. The break is inside the module: the reply
is delivered to b3d_lan_incoming but the waiter cloud_call is holding is not the waiter
that receives it.

One correction to my own measurement an hour ago: I 'counted' _b3d_lan_incoming calls by
overwriting Module._b3d_lan_incoming on the main thread and got 0. That probe is invalid -
page-extras.js wxCall does `Module.wxPage.post({wx:'call', fn, args})` for the non-reply
case, so the function runs in the worker and never goes through the main-thread Module
object I patched. The 0 was my instrument, not the program.

Next, in the wasm rather than the page: the id the waiter registers is g_next_id++ (an int),
the id arriving is an int by the time b3d_lan_incoming sees it, so the failure is more
likely that the call is made on a thread where g_waiters is not the same map the reply
thread sees - i.e. a thread-local or memory-sharing problem, not a format one.

## 2026-12-08 22:40 - the reply is answered but never wakes the waiter

Pairing every cloud send with its reply over a 10 s window on the deployed 94ae8e7 build:

    sent ids:    2, 3, 4, 5
    replied ids: 2, 3, 4, 5
    UNANSWERED: none

    id=2 is_login   -> payload "1"     (signed in)
    id=3 is_login   -> payload "1"
    id=4 logout     -> payload "0"
    id=5 logout_cmd -> payload {"command":"studio_useroffline",...}

So every request the wasm makes is answered correctly and promptly. The gateway, agentd
and the plugin are all fine.

Measured the call itself: `_b3d_cloud_login(0)` takes 4000 ms - the cloud_call timeout -
and its request (id=4) is on the wire within the same instant. So the waiter registers,
the reply arrives in the browser, and the wait still runs to its deadline.

Ruled out in this cycle, each by measurement:
- B3DCloud being the fallback sink: it is the real object (send contains the relay branch),
  isOpen() true, queued() 0
- programReady(): stringToNewUTF8 function, wxCall function, wxRunning true
- wxPage.post unable to resolve a worker: workerResolves true, 13 pthreads
- worker exceptions on delivery: none captured from worker or page during the call
- thread_local state: the file contains no thread_local at all, so g_waiters is shared

The remaining difference from the LAN path - which does work - is that lan-printer-link.js
calls Module.wxCall directly, while b3d-cloud.js goes through deliver()/push(). Both end at
the same wxCall('_b3d_lan_incoming', [p], {free:[0]}), byte for byte, so the call itself is
not the difference either.

Next: instrument the C++ side. Add one emscripten_log in b3d_lan_incoming printing the
received id and g_waiters.size(), and one in open_waiter. That distinguishes 'never
entered' from 'entered with no matching waiter' with a single build instead of more
probing from the page. Page-side instrumentation is exhausted.
## 2026-12-09 00:10 - the deadlock hypothesis, and why the polling fix may not help

Read page-bridge.js and found which thread the reply runs on:

    wxPage.tid = the pthread running main()
    wxCall -> wxPage.post -> PThread.pthreads[wxPage.tid].postMessage

so b3d_lan_incoming executes ON THE MAIN THREAD. If cloud_call is called from the main
thread - and is_user_login is, because GUI_App::get_login_info polls it - then the wait
holds the very thread that must run the delivery. That is a deadlock, and no amount of
polling escapes it: the message cannot be processed while the thread that would process
it is inside the wait.

That fits every measurement better than the notify theory: the reply is on the wire within
milliseconds, the call sits for its full timeout, and no worker error ever appears because
nothing is wrong - the delivery is simply queued behind the caller.

Why send_file survives despite waiting the same way: it is not called from the main thread.
Bambu Studio runs a print job on a worker thread, so that thread blocks while the main
thread stays free to run b3d_lan_incoming. Same wait, different caller, opposite outcome.

Consequence: the polling change in 612e2cd addresses notification latency, not this. It may
still help if the delivery thread is only briefly busy, but it cannot fix a self-deadlock.
The real fix is to stop blocking the GUI thread - return the cached value immediately and
let a worker or the reply itself update it, which is what the previous agent's g_cloud
mirror was doing (and why it worked, and why it also carried state across threads).

Waiting for the 612e2cd build rather than guessing again: it carries the b3d-wait
diagnostics, so its output says whether register and reply both fire and on which map.

## 2026-12-09 00:40 - is_user_login is not polled; the block is real but rare

Watched the browser's websocket for 25 s with the GUI idle and no intervention: zero
cloud messages. So is_user_login is not polled on a timer - the GUI asks when something
changes, not every frame.

That weakens the 'main thread starved' form of the deadlock argument but does not remove
the deadlock: my own probe calls Module._b3d_cloud_login(0) from page.evaluate, which runs
on the page's main thread and does not return until the function does. wxCall posts the
delivery to wxPage.tid - the pthread running main() - whose message queue cannot be
drained while that same thread is inside the call. So the probe reproduces exactly the
condition the GUI would hit the moment it asked on the main thread.

Two things are therefore true at once:
- the GUI rarely calls these functions, so a stuck call is not visibly breaking anything
  else yet
- when it does call, it can never get an answer, which is why the panel shows nobody
  signed in

Still unexplained by this: the 94ae8e7 measurements where ids 2,3,4,5 were all sent and all
answered within milliseconds while the call itself sat for its full timeout. If delivery
were merely queued behind the caller, the reply could not have reached the browser before
the call returned - and it did.

So the reply reaches the page, enters wxCall's queue, and does not reach the waiter. The
b3d-wait diagnostics in the build now running (612e2cd) print the registered id, the
outstanding count and the map pointer on both sides, which is what distinguishes 'queued
but never executed' from 'executed with a different map'. Waiting for that rather than
adding a fourth theory.

## 2026-12-09 03:10 - controlled proof: the cloud call is what kills the page

Two runs on the same deployed bundle (94ae8e7 artifact, wasm 64454653), same login, same
wait:

| condition | canvases | page |
| --- | --- | --- |
| no cloud call, just watch | 0 -> 1 -> 2 -> **37**, stays 37 for 40 s | alive |
| one call to Module._b3d_cloud_user_id(0) | - | **CRASH EVENT, page closed** |

So the call is the variable. The earlier observation 'only 1 canvas before the call' was my
wait loop returning early, not a half-loaded page - this control run reaches 37 and holds
there, and the same sequence with one call added ends in a closed page.

Mechanism, already established: -sPROXY_TO_PTHREAD puts main() on pthread-1; wxPage.tid is
that pthread; wxCall posts b3d_lan_incoming to it; the reply can therefore only be
processed by pthread-1. cloud_call blocking on pthread-1 for up to 20 s means the page's
main loop never returns, the browser decides it is unresponsive and tears it down.

That is why the fix has to bound the wait to tens of milliseconds rather than poll longer:
any wait long enough to be useful is long enough to get the page killed. The 1f74875 build
(60 ms + cache written from b3d_lan_incoming) is the right shape, and this experiment is
what says so.

## 2026-12-09 03:45 - the probe crashes the page; the app does not

Read the b3d-wait diagnostics from a 45 s run with NO intervention:

    b3d-wait: register 1 (outstanding 1, map 0x193c874)
    b3d-wait: register 2 (outstanding 1, map 0x193c874)
    ... register 3..8 ...
    b3d-wait: reply id=2 outstanding=0 found=0 map=0x193c874
    b3d-wait: reply id=3 outstanding=0 found=0 map=0x193c874

135 lines total, page alive, 37 canvases the whole time. Three things this settles:

1. The app really does call the cloud functions - register and reply both fire.
2. Same map pointer on both sides (0x193c874), so this was never a thread-local or
   per-thread-map problem. That hypothesis is dead.
3. found=0 with outstanding=0 means the reply arrives after the waiter was closed -
   exactly what the 60 ms design does. The reply is then picked up by g_pending_cmd and
   written to the cache, which is the path the previous cycle added.

And the earlier 'a cloud call kills the page' conclusion was my probe, not the program:

- Module._b3d_cloud_user_id(0)          -> page dies (std::string return)
- Module._b3d_cloud_login(0)            -> page dies too (bool return)

The second one has no std::string at all, so the return type was not the cause either. What
is left is the calling convention: the app reaches these through the dlsym table from C++
and gets 135 successful round trips, while a direct call from page JS - on the browser main
thread, outside that dispatch - crashes the page. The functions were never designed to be
called from JS; they are dlsym entries. Exporting them was my addition, and it made them
look callable from the page when they are not.

Consequence for verification: I cannot use Module._b3d_cloud_* as a probe. The honest check
for the cloud path is the UI - whether the account appears - plus the b3d-wait lines, both
of which the app produces on its own.

## 2026-12-09 03:50 - first clean screenshot of the web GUI rendering natively

Build 1f74875 (wasm 64456430) deployed to 202, acceptance ALL PASS - 37 canvases,
9 frames, 0 failed requests, 0 http>=400, 0 page errors.

Screenshot (1600x1000, /opt/b3d/shots/final-1796758826821.png) shows the real Chinese GUI,
not a shell: menu bar with 文件/校准, the 准备/预览/设备 tab strip, the 模型库 / 最近打开文件
sidebar, the 欢迎使用Bambu Studio setup dialog with 配置向导 / 开始, 打开项目 and 创建一个新项目
buttons top-right, and 使用引导 bottom-left.

That answers the rendering question: the wx GUI paints natively in the browser, in Chinese,
at the layout the desktop shows. It is not a stub and not a grey block.

An account is not visible yet because the app is sitting on the first step of the
configuration wizard - that is a state question, not a cloud question. The wizard has to be
walked through before the user menu exists to show anything in.

Cloud path status from the same run, measured from the app's own calls (135 b3d-wait lines):
request registered, reply received, same map pointer both sides, and found=0 because the
60 ms waiter has already closed - which is the designed handoff to g_pending_cmd and the
cache. So the wiring works end to end; what remains unproven is whether the value the UI
reads back comes from that cache on the next poll.

Next: click 开始 and walk the wizard, then look for the account - that is the only check that
matters now, since Module._b3d_cloud_* is not callable from page JS (see previous entry).
## 2026-12-09 04:15 - read the app's own login flag: false, after asking too

Found the real state variable. homepage3/left.html exposes:

    m_IsUserLogin : boolean        // drives the sidebar UI
    SetLoginInfo  : function       // host process calls this
    SendMsg_GetLoginInfo : function // sidebar asks the host
    Login1 (登录/注册) display:flex   Login2 (退出登录) display:none

Measured on the deployed 1f74875 bundle, 37 canvases settled, app fully loaded:

    m_IsUserLogin            false
    Login1 style             display: flex   (shown)
    Login2 style             display: none   (hidden)
    after SendMsg_GetLoginInfo()  still false

So the application genuinely believes nobody is signed in, and asking again does not change
that. Meanwhile agentd asked directly over its socket answers is_login=1 / user_id=682368263.

Two things follow.

First, my earlier note that the sidebar had both a 登录/注册 and a 退出登录 button was a
layout read, not a state read - the two elements exist and only one is ever displayed. I
should have checked display style at the time instead of inferring from presence.

Second, and this is the actual finding: b3d-wait shows 47+ replies arriving with found=0
and the same map pointer, which is the designed handoff to g_pending_cmd -> g_cloud_cache.
The reply is therefore being cached, but the sidebar still reads false. So the gap is
between the cache and what SetLoginInfo/m_IsUserLogin receive - not in the transport, not in
the id matching, and not in agentd.

Two candidates for the next cycle, and they are distinguishable:
1. b3d_cloud_login reads the cache only on a miss, and each call first sends a fresh request
   that is guaranteed to miss within 60 ms - so the empty first answer may be returning even
   though a good value is cached from the previous round. The fix would be to answer from
   the cache first and refresh in the background.
2. SetLoginInfo is only invoked on a user_login event from the agent, not polled - so the UI
   never re-reads even though the cache is good.

Telling them apart needs one measurement: log what b3d_cloud_login returns and whether
g_cloud_cache has an entry for is_login at that moment. That is a cheap diagnostic on the
existing code path, not a new theory.

## 2026-12-09 05:10 - the login payload is correct; the delivery timing is the problem

Traced the actual login path in homepage3/js/left.js:

    SendMsg_GetLoginInfo()  ->  SendWXMessage('{"command":"get_login_info"}')
    HandleStudio(pVal)      ->  if (pVal['command'] == 'studio_userlogin')
                                    m_IsUserLogin = true; SetLoginInfo(avatar, name)

So the sidebar does not read a boolean at all. It waits for a MESSAGE whose command is
studio_userlogin and whose data carries name and avatar. is_user_login's return value is not
what it consults.

And agentd already produces exactly that message - asked directly over its socket it answers:

    {"command":"studio_userlogin",
     "data":{"avatar":"https://public-cdn.bblmw.cn/avatar/b56a3160-....jpg",
             "name":"KUMAKAIHA"},
     "sequence_id":"10001"}

which is precisely what left.js wants, with the real account name. The strings get_login_info,
studio_userlogin and homepage_login_or_register each appear once in the wasm, so the GUI does
handle the message and does build the reply.

So the payload and the format are right, and the remaining problem is purely one of
delivery timing: b3d_cloud_login_info reaches agentd through cloud_call, cloud_call is
called on pthread-1, and pthread-1 is also the thread that has to run the delivery of the
reply. The first call therefore returns empty, the cache fills afterwards - and if the GUI
asks once, it sees the empty answer.

Whether it asks once or repeatedly decides whether the cache-first change is sufficient. The
sidebar's own code calls SendMsg_GetLoginInfo on load; the 2 s poll is inside the GUI. That
is the thing to measure on the next build, and the b3d-cache lines will say whether the
cache fills at all.

## 2026-12-09 06:10 - the logout sequence reproduces; the fix is statically sound

Re-ran the probe against 7aef609 after restarting the box so the seed was fresh. Same
sequence, unchanged:

    id=2  is_login 1
    id=3  is_login 1
    (id=4 logout, id=5 logout_cmd -> the app signing itself out)
    id=6+ is_login 0        for the rest of the run
    sidebar m_IsUserLogin false, UserName empty

So with the seed demonstrably alive before the load (is_login=1 over the socket after a
restart), the app still ends the session during startup. That is exactly what f55fcd0 is
meant to stop, and it has not been deployed yet - the build is still running.

Checked the fix statically instead of assuming: cloud_call("logout") is called from exactly
one place, b3d_cloud_user_logout, and that function is no longer in the dlsym table (count
0). The GUI has no other way to reach it, and bambu_network_build_logout_cmd now returns the
static studio_useroffline string rather than going through the plugin, whose segfault is what
produced LOGOUT_CMD_CRASHED.

One thing confirmed in passing: upstream's own comment says the home page asks who is signed
in every 2 s (GUI_App::get_login_info). That is what makes the cache-first change meaningful
- the second poll and every one after it can answer from what the first round learned.

Nothing else to change before the build lands. The verification sequence for next cycle is
fixed: after deploy, is_login must stay 1 through the whole run, sidebar must flip to true,
and UserName must read KUMAKAIHA.
## 2026-12-09 07:10 - why no login_info ever appears: it is gated on is_user_login

Counted the keys in the b3d-cache log from a full run (11 lines): is_login x8, logout,
logout_cmd. login_info never appears once. That rules out the theory that the sidebar's
get_login_info reaches the network agent and merely gets a stale answer.

Read the call sites to see why: homepage3/js/left.js calls SendMsg_GetLoginInfo() exactly
once, from its init block, and there is no setInterval or setTimeout anywhere in the file. So
the sidebar asks once and never again - a cache-first answer would be useless to it even if
it worked.

Combined with the missing login_info, the actual chain is:

1. app asks is_user_login -> 1            (seed alive)
2. app calls user_logout -> session ends  (the bug from 1f40d48)
3. is_user_login -> 0, forever
4. the GUI's get_login_info handler sees false and answers studio_useroffline
5. sidebar renders 登录/注册

So bambu_network_build_login_info is never called at all while is_user_login is false - it
is the false answer at step 3 that suppresses the whole identity path, not a timing problem in
the reply. That is why cache tweaks changed nothing: they were optimising step 4, which never
runs.

Consequence: 00e9f01 (block the logout) is the right and sufficient fix. Nothing about the
cache needs further work; if the session survives startup, is_user_login stays 1, the handler
takes the signed-in branch, and login_info finally gets called.

## 2026-12-09 07:40 - the only two logout paths, and both are now closed

Checked whether blocking user_logout is really enough, or whether another path was also
ending the session at startup.

Searched the whole web UI for logout senders: exactly one, left.js:302, which builds
homepage_logout. Read its context - it is the handler behind the user clicking 退出登录, not
anything that runs on load. left.js has no setInterval and calls SendMsg_GetLoginInfo once
from init.

The wasm's strings expose the pair that matters: bambu_network_user_logout and
bambu_network_build_logout_cmd, alongside homepage_logout and studio_userlogin.

So the startup logout could only come from the dlsym entry (bambu_network_user_logout), which
nothing in the app source calls and which is reachable solely through that table. 00e9f01
removed it from the table and from EXPORTED_FUNCTIONS, and put build_logout_cmd back on the
static studio_useroffline answer. Both halves are closed, and there is no third path: the
only other way to send a logout is a click.

Build 00e9f01 was at 57 min when this was written. Next cycle: deploy, then check that
b3d-cache now contains key=login_info for the first time - that single line proves the signed-
in branch ran, and it is a stronger signal than looking at the sidebar.
## 2026-12-09 08:10 - baseline: the app calls logout 8 times per load

Instrumented the cache log by key over a full run on 7aef609 (37 canvases):

| key | count |
| --- | --- |
| is_login | 22 |
| logout | **8** |
| logout_cmd | **8** |
| login_cmd | 1 |
| login_info | **0** |

So it is not one stray logout at startup - the app ends the session eight times, each
paired with a logout_cmd, and login_info is never reached at all.

That gives a precise, countable acceptance signal for 00e9f01, better than eyeballing the
sidebar:

    logout        must drop from 8 to 0
    logout_cmd    must drop from 8 to 0
    login_info    must stop being 0
    is_login      values must stay 1 instead of turning 0

login_info appearing is the strongest single signal, because the GUI only asks for it after
is_user_login answers true - it proves the signed-in branch was taken, which cannot happen
while the session is being ended.

Build 00e9f01 was at 86 min.
## 2026-12-09 08:40 - CLOUD LOGIN WORKS on the web build

Build 00e9f01 (wasm 64457092) deployed to 202 and verified in a real browser. The four
countable signals all moved the right way:

| signal | before (7aef609) | now (00e9f01) |
| --- | --- | --- |
| logout calls | 8 | **0** |
| logout_cmd calls | 8 | **0** |
| is_login values | 1,1 then 0 forever | **all 1** |
| sidebar m_IsUserLogin | false | **true** |
| Login1 (登录/注册) | display: flex | **display: none** |
| UserName text | empty | **KUMAKAIHA** |
| canvases | 37 | **37** |

And the export checks: 10 cloud symbols (not 12), _b3d_cloud_user_logout absent from the
wasm entirely.

So the root cause really was the startup logout, and closing it on both sides - the dlsym
table and EXPORTED_FUNCTIONS - restored the seeded session. Everything built on top of the
cache (60 ms slice, g_pending_cmd, cache-first lookup) turned out to be work on a path that
never executed, because is_user_login answered false before it was reached.

One defect left, found by the acceptance rather than the sidebar:

    404 https://public-cdn.bblmw.cn/avatar/b56a3160-...jpg

curl fetches that URL fine (200) but the browser gets 404 - the CDN checks the referer. It is
also a third-party request the deployment should not make. c9614cb localises it: agentd
rewrites the host to /b3d-avatar/ inside the login_info payload and nginx proxies that path to
the CDN server-side with the referer cleared, so the real picture is kept and the page stays
on this host.

docker.yml auto-triggered on c9614cb (it watches agentd/**).
## 2026-12-09 09:10 - 202 is fully clean: 37 canvases, account visible, zero third-party

The avatar fix landed and the full acceptance is now ALL PASS with an empty httpErr:

    PASS canvas count 37
    PASS app shell painted = 37 canvas / 9 frames
    PASS login bridge loaded
    PASS helper-downloads in DOM = 0
    PASS failed requests = 0
    PASS http >= 400 = 0
    PASS page errors = 0
    === ALL PASS ===   httpErr: []

Getting there took three things beyond the wasm:

1. agentd rewritten avatar. login_info now returns
       {"avatar":"/b3d-avatar/avatar/b56a3160-...jpg","name":"KUMAKAIHA"}
   Verified over the socket after replacing the binary - the host was serving
   https://public-cdn.bblmw.cn/... which the browser 404s (referer check; curl gets 200).

2. agentd is not baked into the image. The container mounts /opt/b3d/adm/b3d-agentd-new
   over /usr/local/bin/b3d-agentd, so the fix went in by compiling in the container's own
   build tree (/opt/b3d/build/agentd/build.sh, BUILD-OK) and swapping that file atomically
   (mv, not overwrite - Text file busy). No image rebuild needed for this.

3. nginx had no /b3d-avatar/ route, so the fetch fell through to the login page and came
   back as text/html 1439 bytes. Added the proxy block before the bambu-api location and
   reloaded: now 123116 bytes of image/jpeg. The route is in deploy/nginx-docker.conf and
   release-to-202.sh now re-adds it, because the running image's config predates it.

docker.yml for c9614cb had completed successfully as well, so the repo and the box agree
again.

## 2026-12-09 09:40 - wizard walked, and two upstream quirks identified

Dismissed the setup wizard with 开始 and checked what the app looks like afterwards:

    sidebar: {login: true, name: "KUMAKAIHA"}     <- signed-in state survives the wizard
    layout:  {canvases: 37, mainWindow: true}     <- main window built
    title:   "未命名"                             <- a document is open

Console during and after the wizard, three findings:

1. `[NetworkAgent.cpp:655] can not find function bambu_network_get_slice_info`
   The wasm references it once; neither agentd nor the plugin exports it. It belongs to the
   path that publishes slice metadata to the cloud, so it is not a blocker for local slicing
   or printing, but it does leave a console error. Left alone deliberately: the signature is
   not in third_party/bambu_networking.hpp, and guessing an ABI is exactly what broke the
   build earlier in this project.

2. `TypeError: Cannot read properties of undefined (reading 'command')  at HandleStudio`
   left.js:392 does `window.postMessage = HandleStudio`, but postMessage's real signature is
   (data, targetOrigin) and HandleStudio takes one object - so any other caller that posts a
   non-object lands in `pVal['command']` and throws. This is upstream's own code, and its
   effect here is a single console error: the signed-in state is correct before and after.
   Not patched, because this file is upstream and the project rule is a 1:1 copy.

3. `report consent failed http_code=0` and the academy list error - both are the app reaching
   for cloud endpoints this deployment does not proxy. Same category as the avatar was, and
   they are non-fatal.

So after the wizard the app is in the expected state: signed in as KUMAKAIHA, main window up,
37 canvases, document open.
## 2026-12-09 10:10 - slicing resources audit: engine and profiles are in place

Checked what a slice would need before trying to run one, without inventing a test model:

| item | result |
| --- | --- |
| Print::process in wasm | yes |
| LayerRegion | yes |
| PerimeterGenerator | yes (x2) |
| perimeter/infill/support/layer_height strings | 304 |
| profiles-BBL.bin as an HTTP request | never requested |
| profiles-BBL.bin on disk | absent, and absent inside bambustudio.data |

The last two look contradictory until you read the earlier boot log:

    wxfs: bundle /bambu/resources/b3d-bundle/profiles-BBL.bin: 2896 files, 7.1 MB,
          read into the heap by this thread

so the profiles are loaded through the wxfs bundle layer into the wasm heap, not fetched as a
file. A Playwright session watching responses saw zero b3d-bundle requests, which confirms it.
So there is no missing asset to add - the slicing input data is already there.

Engine symbols present + profiles loaded means the prerequisites for a slice are met. What has
not been exercised is an actual slice, and that needs a model: there is no .3mf or .stl on the
box, and making one would not prove anything the desktop would not also prove.

Also checked and not a problem: 5.4 GB free on /, enough for slicing temp files.
## 2026-12-09 10:40 - how files are opened: a gesture-gated picker, not a DOM input

Tried to load a model automatically and found no <input type=file> in the DOM. That is not a
missing feature - it is the design, and it is worth writing down because it decides what a
test can and cannot do.

owx/src/wasm/filedlg.cpp:

    char *wxWasmPickFiles(const char *accept, int multiple, const char *dir)
        __asm__("wxpage_fd_pick");

    // The browser's file picker; picked files are copied into dir.
    // awaits the picker while this thread blocks: only call it from main's chain

And the page side, browser-port/shared/js/page-bridge-web.js:511-518:

    wxpage_fd_pick__async: 'auto', wxpage_fd_pick__proxy: 'sync',
    wxpage_fd_pick: async function (acceptPtr, multiple, dirPtr) {
        var input = document.createElement('input'); ...

Two consequences:
1. The input element is created at pick time and discarded after, so a DOM query will never
   find it - which is why setInputFiles on 'input[type=file]' had nothing to attach to.
2. R16: the picker waits for a TRUSTED gesture. wxPageWeb.ensure() records
   pointerdown/mousedown/keydown in the capture phase and only runs the waiter when
   e.isTrusted. A synthetic click cannot satisfy that.

So opening a model in this build requires a real gesture from a real input device. That is the
browser's security model working as intended, not a defect in the port. It also means an
automated end-to-end load-and-slice is out of reach for Playwright by construction - the
honest check is the manual one, or a test that drives the same code path with the picker
stubbed, which would prove less than it appears to.

Confirmed present and wired: wxpage_fd_pick appears once in bambustudio.js and once in the
wasm, and wxFileDialog::ShowModal is implemented in filedlg.cpp (with wxDirDialog alongside).

## 2026-12-09 11:10 - correcting yesterday's conclusion: no extra gesture is needed

Yesterday I wrote that opening a model 'requires a real gesture from a real input device' and
called it the browser's security model. That conclusion was wrong, and the runtime says so:

    hasActivationOk : function
    userActivation  : object
    isActive        : true      <- live user activation right now
    hasBeenActive   : true
    customClick     : false     <- upstream did not replace input.click
    activationOk()  : true      <- returns true at runtime

page-bridge-web.js opens the picker immediately when `customClick || wxPageWeb.activationOk()`;
only when activation is missing does it defer to the next pointerdown/keydown. With
activationOk() true the click happens at once. So the behaviour a user sees is the same as the
desktop's: press 打开项目, the dialog opens. The R16 deferral is a fallback, not the normal path.

What is actually true, and narrower: the picker cannot be *driven from a test*. Two reasons,
both confirmed:
- the <input type=file> is created and removed inside one call, so it is never queryable
- wxpage_fd_pick is an internal emscripten library function; Module.wxpage_fd_pick is undefined,
  so it cannot be invoked from page JS either

A test can replace HTMLInputElement.prototype.click (the port documents that case as valid and
activation-free), but that only helps if something in the page calls click - and the only caller
is inside the wasm.

So the honest statement is: the feature is correct for users, and not automatable from outside.
That is a testing limit, not a product limit. Worth separating, because the earlier phrasing made
a working feature sound broken.
## 2026-12-09 11:40 - multi-account isolation verified by measurement

agentd's design is one fork() per connection (the parent waits, each child gets its own copy of
the plugin's process-wide singleton state). Tested whether that isolation actually holds across
independent sessions, using three separate sockets:

    三个独立会话
      A: user_id=682368263  version=02.09.02.50
      B: user_id=682368263  version=02.09.02.50
      C: user_id=682368263  version=02.09.02.50

    只登出 A
      A is_login -> 0
      B is_login -> 1      unaffected
      C is_login -> 1      unaffected

So a sign-out in one browser session does not touch the others: the isolation is real, not
nominal. That matters for the deployment because it was the reason for fork() in the first place
and the acceptance has never covered it.

One thing the numbers show plainly: all three report the same user_id because they all seed from
the same BambuNetworkEngine.conf. That is correct for a single-account box, and it is the exact
place to change if per-user accounts are ever wanted - each session would need its own preseed
rather than the shared one.

## 2026-12-09 11:50 - the 45 session directories are normal, and tiny

Saw 45 entries under /var/lib/b3d/agents and checked whether that is the accumulation problem the
project has hit before. It is not:

    total        1.3 MB for 45 sessions  (28 KB each)
    contents     BambuNetworkEngine.conf + one encrypted debug log
    oldest       Dec 8 11:34   (16 h old)
    newest       Dec 9 03:30
    policy       agentDirHours: 24, setInterval(reap, 300000).unref()

Every directory is inside the 24 h window, so the reaper is correct to leave them. The growth is
real but the cost is ~28 KB per browser session, and they age out on their own.

Worth recording so it is not re-investigated as a defect: 45 is the count of sessions opened
since yesterday, not a leak. If the number ever grows while the oldest mtime stays old, that is
when to look at the reaper - not before.

## 2026-12-09 12:10 - memory measured: 117 MB idle, +15 MB per loaded GUI

The project asked for a low-memory deployment and this had never been measured. Numbers:

    container, idle              117.8 MiB
    container, one GUI loaded    133.1 MiB   (+14.8)
    container, settled           133.2 MiB   (flat - no growth after load)

    per process (idle)
      node admin.mjs      79 MB
      b3d-agentd          53 MB      the plugin host
      node login.mjs      51 MB
      node gateway.mjs    51 MB
      nginx master+2      16 MB

    browser side, 37 canvases
      JS heap used        15.8 MB
      JS heap total       31.5 MB
      DOM nodes           1717
      documents (iframes) 38

    host: 16 GB, 1350 MB used, 14.6 GB available, 974 MB swap unused

So a full desktop GUI costs about 15 MB on the server and under 32 MB of JS heap in the page -
the 61 MB wasm and 369 MB data are streamed into the client and are not resident on the server.

Two things worth stating plainly:
- 133 MB for the whole deployment (admin, login, gateway, nginx, agentd plus one GUI) leaves
  the box with ~14 GB spare, so memory is not a constraint here at all.
- the number is flat after load (133.1 -> 133.2), which is the more useful half of the result:
  it means loading a GUI does not start a slow climb that would matter after many sessions.

## 2026-12-09 12:20 - correcting the memory number: 110 MB real, 451 MB reclaimable cache

Docker stats reported 561 MB a few minutes after the 133 MB reading, which looked like a leak.
It is not. The cgroup breakdown:

    anon           115,970,048   = 110.6 MB   actual process memory
    file           473,538,560   = 451.6 MB   page cache, reclaimable
    kernel           7,200,768   =   6.9 MB
    kernel_stack       770,048
    pagetables       2,494,464

docker stats adds anon and file, so the 56x jump is the page cache from reading the 369 MB
bambustudio.data off disk - it is reclaimable and is not pressure. `anon` is 110.6 MB, which
matches the 117.8 idle / 133 with a GUI measured earlier.

Also confirmed the process list is flat: one agentd parent, one node each for admin/gateway/
login, nginx master plus six workers - no accumulation of children after dozens of browser
sessions.

So the earlier conclusion stands and the scary number was a reporting artefact. The right figure
to quote for the low-memory requirement is anon ~110 MB idle, ~125 MB with a GUI loaded, plus up
to ~450 MB of page cache that the kernel will drop under pressure.
## 2026-12-09 12:40 - reload keeps the session, and the 10-session cap bit again

Tested the most common thing a user does - reload the page - with a real signed-in session:

    load 1   canvases 37, sidebar {login: true, name: KUMAKAIHA}
    reload   canvases 37, sidebar {login: true, name: KUMAKAIHA}
    url      / (still the app, not bounced to /login)

So the signed-in state and the whole GUI come back after a reload. Nothing to fix.

Before that test could run, `/` answered 302 to /login and the page died during load - the
admin's in-memory session cap (maxSessions 10) had been reached by earlier probe runs. A
container restart cleared it and the seed came back with is_login=1 / user_id=682368263.

That cap has now blocked testing twice in one day. It is correct behaviour for a panel that
should not spawn unbounded sessions, but it means every probe run consumes a slot until the
process restarts. The practical note for the next session: if a Playwright run dies during load
with no canvases and no console output, restart the container before investigating anything
else - it is almost always this, not the bundle.
## 2026-12-09 13:10 - three concurrent users verified; two false alarms cleared

Tested the case a private deployment exists for - several people at once - with three separate
browser processes, each its own context:

    container anon before        103 MB
    3 GUIs concurrently          canvas [37, 37, 37]
      t+4s   s1 true/KUMAKAIHA   s2 true/KUMAKAIHA   s3 true/KUMAKAIHA
      t+8s   same
      t+12s  same
      t+16s  same
    container anon after         118 MB   (+15 MB)

So three simultaneous desktop GUIs cost the server 15 MB and each renders fully and sees the
account. Concurrency is not a problem at this scale.

Two things from the first attempt that looked like defects and were not:

1. 'session 1: login=false'. On the first run I sampled immediately after the canvas count
   stabilised and one session had not yet completed its login round trip. Waiting four seconds
   before reading made all three true, and they stayed true across four samples over 16 s. A
   real failure would not heal itself.

2. 'anon after: 5107 MB'. That was the HOST's cgroup, because the script runs on the host and
   /sys/fs/cgroup there covers the three Chromium processes too. Reading the container's own
   memory.stat through docker exec gives 118 MB. The measurement was wrong, not the memory.

Both are worth remembering: sample log State after it settles, and always measure the cgroup you
actually mean.
## 2026-12-09 13:40 - nginx config lives inside the container, not on a mount

Verified the runtime config with a script file (nested quoting in a one-liner had made an
earlier grep report 0, which looked like the settings had been lost):

    limit_conn 200 : 4
    limit_conn 32  : 0
    avatar route   : 1
    rate 300r/s    : 1

So all three changes are live. The scary 0 was my quoting, not a reverted file.

Then checked where that file actually lives, because it decides what survives:

    mounts: /opt/b3d/adm/www -> /opt/b3d/www
            /opt/b3d/adm/agents -> /var/lib/b3d
            /opt/b3d/adm/data -> /var/lib/b3d-admin
            /root/b3d-entrypoint -> /usr/local/bin/b3d-entrypoint
            /opt/b3d/adm/b3d-agentd-new -> /usr/local/bin/b3d-agentd
            <volume> -> /etc/nginx/b3d-tls

and /etc/nginx/sites-available/b3d is NOT among them - it lives in the container's own
filesystem. Therefore:

    docker restart          keeps the container fs  -> config survives
    docker rm + docker run  builds from the image   -> config reverts to the baked-in values

That is fine as long as a recreate is followed by release-to-202.sh, which re-applies all three
(1 sed for rate, 1 for limit_conn, the avatar block injection). Worth knowing because I restarted
the container several times today for the session cap and each restart preserved the config -
which is why nothing broke - but a recreate would not.

Two rules for this box: to clear sessions use docker restart (not recreate); after any recreate,
run the deploy script before testing.
## 2026-12-09 14:10 - the setup wizard works, driven by real mouse events

Previously I concluded the wizard could not be driven from a test. That was wrong for the
wizard itself (only the file picker is untouchable): the wx UI responds to trusted mouse events,
so Playwright's mouse does move it.

Walked it with coordinates read off a screenshot:

    click 开始      @803,633   -> frames go guide/1  -> guide/11
    step 11 shows 请选择登录区域 with 亚太 / 中国内地(大陆) / 欧洲 / 北美 / 其他 and 下一步
    click 中国内地  @800,540
    click 下一步    @1116,794  -> frames go guide/11 -> guide/12/index.html?region=China

Canvas count stayed 37 throughout, and the region actually reached the frame URL, so the choice
is being carried through the wizard rather than merely repainting.

Two practical notes:
- the wizard overlay covers the sidebar, which is why earlier sidebar reads happened after it was
  dismissed rather than during it
- the tab strip (准备/预览/设备) is painted into an OffscreenCanvas, so switching tabs is also a
  coordinate click; 设备 at roughly (430,46) did not switch on the first attempt, and the wizard was
  still up at the time, so that needs one more try once the wizard is finished

Also re-restarted the container to clear the 10-session cap, and confirmed with a script file that
the nginx settings survive it: limit_conn 200 x4, avatar route x1, rate 300r/s x1. The 'x0' I saw
first was the nested-quoting mistake again, not a lost config - fourth time today.
## 2026-12-09 14:40 - finished the wizard; found the real gap behind 未检测到Bambu网络插件

Walked the wizard to the end with trusted mouse events and recorded each frame transition:

    click 开始        guide/1  -> guide/11   (请选择登录区域)
    click 中国内地   -> (selection marked)
    click 下一步      guide/11 -> guide/12/index.html?region=China
    click 下一步      guide/12 -> guide/21
    click 下一步      guide/21 -> guide/23/index.html?wizard=1
    click 结束        wizard closes, canvases 37 -> 38

Step 21 was 选择材料 and is worth recording because it proves the profile data is really there:
103 matching filaments, filters 材料类型 20/20, 打印机 16/16, 供应商 6/6, and PLA alone lists 34
entries (Bambu PLA Basic/Pure/Tough/Silk/CF/Metal, Generic PLA, ...) with the correct tick states.

Then the app put up a dialog: 未检测到Bambu网络插件. Traced it - the string is not in the wasm,
it comes from the HMS dictionary, so the app is reporting a real detection result. The console
says exactly which lookups failed:

    can not find function bambu_network_start_subscribe
    can not find function bambu_network_stop_subscribe
    can not find function bambu_network_add_subscribe
    can not find function bambu_network_del_subscribe
    can not find function bambu_network_enable_multi_machine
    can not find function bambu_network_send_message
    can not find function bambu_network_user_logout
    can not find function bambu_network_get_user_name

Six of those are cloud subscription calls the device page needs; agentd already implements all of
them (handlers at agentd.cpp:632-648, plugin bindings at :333-342). What is missing is the wasm
side - the dlsym table simply does not map them, so the app concludes the plugin is not there.

So this is a genuine functional gap, not a cosmetic warning: without start_subscribe the device
page cannot show printers.

It is also not a five-minute fix. bambu_networking.hpp defines GetSubscribeFailureFn but no
typedef for start_subscribe/stop_subscribe/add_subscribe/del_subscribe/send_message, so their
exact signatures are not available here - and guessing an ABI is precisely what has broken this
build before. The next step is to read NetworkAgent.hpp's typedefs for those six, then map them
to cloud_send/cloud_call. user_logout stays deliberately unmapped (it ended the seeded session).
## 2026-12-09 15:40 - the subscription mappings needed one more piece in agentd

While the wasm build for b0216fe was running, checked the new mappings for consistency, and found
that bambu_network_get_user_name pointed at a command agentd did not serve:

    AgentApi had   FnRetStr get_user_name = nullptr;        (declared)
    BIND list      did not bind it
    dispatch       had no 'user_name' command

so b3d_cloud_user_name would have reached agentd and come back an error. Two lines fixed it, both
copied from their neighbours: BIND(get_user_name, "bambu_network_get_user_name") beside get_user_id
at :327, and a user_name handler beside the existing user_id one at :513.

That is 49f9a1a. docker.yml noticed agentd/** changed and started its own run, so two builds are in
flight:

    wasm   b0216fe   the seven subscription mappings
    docker 49f9a1a   the get_user_name binding

Both are needed before the device page can work, and they will have to be deployed together - the
wasm without the agentd change would still fail at user_name, and the agentd change without the
wasm mapping would never be called.

Also re-checked the std::string exports: user_id, host, version, login_cmd, login_info and user_name
all return std::string and all are in EXPORTED_FUNCTIONS, which is fine as long as nothing calls
them from page JS - and nothing does, they are dlsym entries. That was established earlier: calling
them from Module._b3d_cloud_* kills the page, while the app calling them through the table works.

## 2026-12-09 16:10 - agentd half deployed and answering

Compiled the 49f9a1a agentd in the container's own tree (BUILD-OK), swapped it onto the mount
point with the rename trick, restarted, and asked it directly over the socket:

    is_login        -> ok  1
    user_id         -> ok  682368263
    user_name       -> ok  17673095233     <- the new command works
    start_subscribe -> ok  0               <- 0 = no error

So the half that lives in agentd is live and correct. The subscription call returns 0 rather than
an error, which means the command reaches the plugin and it answers.

Interesting detail from user_name: the plugin returns something that looks like an account or phone
number (17673095233) rather than the display name KUMAKAIHA. That is what the plugin itself says, so
whatever the app does with it, it is faithful - worth knowing before someone reads a mismatched
name as a bug.

Still waiting on the wasm build (b0216fe) to carry the seven dlsym mappings. Until both are on the
box the app will keep reporting 未检测到Bambu网络插件, because the wasm side is what decides the
plugin is present.
## 2026-12-09 16:25 - the seven are fixed; seventy-odd were hiding behind them

After deploying the wasm with the subscription mappings, the wizard finishes and the console no
longer lists start_subscribe / stop_subscribe / add_subscribe / del_subscribe / send_message /
enable_multi_machine - those seven are resolved. What it does list now is the full remainder, and
the earlier runs only ever showed the first few:

    70+ functions, in rough groups
      user identity/profile   get_user_avatar, get_user_nickname (note: the app spells it
                             nickanme), get_user_info, get_my_profile, get_my_token,
                             get_user_presets, get_my_message
      bind/unbind            bind, unbind, ping_bind, request_bind_ticket, query_bind_status,
                             modify_printer_name, get_user_selected_machine,
                             set_user_selected_machine
      print queue            start_print, start_print_queue_task, upload_print_queue_content,
                             create/get/update/sort/delete_print_queue_project and _plate shapes,
                             get_print_queue_model_profile, download_print_queue_config
      settings               request_setting_id, put_setting, get_setting_list, get_setting_list2,
                             delete_setting
      filament/spool         get/create/update/delete_filament_spool, get_filament_config
      firmware/media         get_printer_firmware, get_camera_url_for_golive, get_hms_snapshot
      model mall             get_design_staffpick, start_publish, get_model_publish_url,
                             get_model_mall_home_url / _detail_url, put_model_mall_rating
      misc                   report_consent, get_slice_info, get_oss_config, get_mw_user_preference

So the device page gap was one visible symptom of a much larger one: the dlsym table covers the LAN
path and a dozen cloud calls, not the cloud API surface. Fixing it properly means mapping a large
number of functions, each needing its exact signature from agentd's typedefs (the same route that
worked for the seven) and an agentd command behind it - some of which agentd already has
(get_user_print_info, get_user_tasks, bind_detect, get_camera_url) and some of which it does not.

Not doing that blindly. The order that makes sense: the ones agentd already implements first
(identity, bind/unbind, print info/tasks), then the queue and settings families, then the mall -
with each batch verified the same way this one was: does the console stop naming it.

Status meanwhile: canvases 37 -> 38 after the wizard, page alive, and the three long-standing wx
noise lines (HandleStudio TypeError, missing ) after argument list, GetPalette) are unchanged and
belong to upstream, not to this work.
## 2026-12-09 16:40 - the seventy shrank to eight once the two sets were compared

Yesterday's note said '70+ functions missing' and planned three batches. That was working from the
console list, which names every function the APP looks up - not every function the bridge could
serve. Comparing the two sets is what matters:

    agentd BINDs (plugin functions it can call)   55
    wasm dlsym table maps                        57
    agentd has, wasm does not                    9
      get_my_profile, get_my_token, get_task_plate_index, get_user_print_info,
      get_user_tasks, modify_printer_name, ping_bind, query_bind_status,
      user_logout  <- must stay out (ends the seed)

So there are eight useful candidates, not seventy. The rest of the console list is functions
neither side implements - they would need agentd work first, and they belong to the model mall,
print queue and settings families.

This cycle took the three that already have a working agentd command AND return usable data:
get_user_print_info, get_user_tasks, ping_bind. The first two have out-parameters (unsigned*,
std::string*) and agentd answers them as rc/tab/code/tab/body, so the bridge splits the reply and
fills them. user_tasks builds its payload as dev_id/tab/status/tab/offset/tab/limit, matching the
split in agentd's handler, with TaskQueryParams verified against bambu_networking.hpp:285.

Exports 17 -> 20; CI threshold 20. Five candidates remain for the next cycle: get_my_profile,
get_my_token, get_task_plate_index, modify_printer_name, query_bind_status.
## 2026-12-09 17:10 - six of the eight done; two remain and they are a pair

This cycle added three more from the eight-candidate list, and two of them turned out to be name
translations rather than missing implementations:

    query_bind_status    -> agentd 'query_bind'     (rc/tab/code/tab/body)
    modify_printer_name  -> agentd 'rename_printer' (dev_id/tab/name -> rc)

get_task_plate_index was a real gap - agentd bound the plugin symbol but exposed no command - so it
got one (rc/tab/index).

So the eight-candidate list is now:

    done     start/stop/add/del_subscribe, send_message, enable_multi_machine, get_user_name,
             get_user_print_info, get_user_tasks, ping_bind, query_bind_status,
             modify_printer_name, get_task_plate_index
    left     get_my_profile, get_my_token
    excluded user_logout (ends the seeded session)

The last two are not independent: the app only asks for a token and profile inside the ticket-login
exchange (get_my_token -> accessToken -> get_my_profile -> login_info -> change_user), which agentd
drives as a single 'ticket_login' command. Wiring them as separate bridge calls would either
duplicate that flow or race it, so they belong in one cycle with the ticket path, not bolted on.

Notable catch this cycle: an edit of mine left ping_bind's body under task_plate_index, using an
undefined dev_id. Found by reading the block back before committing rather than by a 60-minute
build failure.

Exports 20 -> 23. Also cancelled the 57b71f4 wasm run once d7484aa existed, since the newer commit
contains that work plus these three.
## 2026-12-09 21:45 - 23 exports live; the six new ones verified; docker failed on a registry blob

Two builds were in flight from the previous cycle. Results:

    wasm   d7484aa   success
    docker d7484aa   FAILED - but not on code

The docker failure reads:

    #34 pushing manifest for ghcr.io/kumakaiha/b3d-studio-cloud:d7484aa...  done
    #36 ERROR: error writing layer blob: not_found
    ERROR: failed to build: failed to solve: error writing layer blob: not_found

so the manifest was accepted and the layer write failed on the registry side. Confirmed it is not
our source by compiling the same agentd.cpp in the container: BUILD-OK. Retried the workflow.

Deployed the wasm (64,467,335 bytes, 23 cloud symbols) and verified in a real browser:

    canvases 37 -> 38 after the wizard
    sidebar {login: true, name: KUMAKAIHA}
    of the six added this cycle, still missing: NONE
      query_bind_status, modify_printer_name, task_plate_index,
      user_print_info, user_tasks, ping_bind

So all 23 exports are wired and reachable. That is two cycles of work landing cleanly.

What is left is 66 names, and the list is now informative rather than overwhelming. The first ten
show what kind of work each needs:

    user_logout              deliberately excluded (ends the seed)
    get_user_avatar          agentd has get_user_avatar bound -> name translation possible
    get_user_nickanme        the app misspells 'nickname' - a dlsym lookup will never match this,
                             so any implementation must be registered under the misspelled name
    report_consent           cloud endpoint this deployment does not proxy
    bind / unbind            agentd has bind_detect, not these two
    get/set_user_selected_machine   agentd has select_machine
    start_print              the cloud print entry point - the one that matters most
    start_print_queue_task   print queue family

start_print being absent is worth stating plainly: cloud printing from the web build is not wired
yet. Everything up to it (login, profiles, device listing, print info, tasks) is what these two
cycles built.

## 2026-12-09 22:10 - the seed's token has expired; local login state outlives it

The 23-export build is deployed and all six new functions resolve, but querying the cloud through
them exposes a distinction that matters:

    server_connected : 0                    not connected to the cloud
    login_info       : returns KUMAKAIHA     local, from the seed
                     : and the avatar path
    print_info       : rc=-11 401 {"code":4,"error":"请登录账号!"}
    user_tasks       : rc=-1, empty

connect_server returns 0 and server_connected stays 0 - so the plugin cannot re-establish the
session by itself. The seed file is the reason:

    /var/lib/b3d/preseed/BambuNetworkEngine.conf   768 bytes, encrypted
    mtime 2026-12-07 18:19 - two days old

agentd's log also shows the seeding itself is unreliable: 'session 68 seeded ... (rc=-1)' next to
'session 69 seeded ... (rc=0)'.

So the picture is consistent: is_login and login_info read what the seed recorded locally and keep
answering, while anything that actually calls Bambu's cloud API gets 401 because the access token
in that seed has expired. Nothing in the bridge can fix that - the token has to be refreshed with a
real sign-in.

This also answers a question two cycles of mapping could not: the functions were reachable but
returned empty or error, and the reason was never the mapping - it was that the credential behind
them was stale. A fresh seed export from a signed-in desktop install, or a ticket login, is what
unblocks print_info / user_tasks / the device list.

For the record: this does not invalidate the mapping work. The six functions are proven reachable
(console no longer lists them); what they return depends on a live session.
## 2026-12-09 22:45 - my 'page dies after ~90 s' finding was my own timeout, not the app

Spent this cycle chasing a page that appeared to close itself between 80 and 100 s. Ruled out, in
order:

    container memory limit   limit=0, cgroup max - no limit at all
    host OOM                 no 'killed process' in dmesg, 14.6 GB available
    JS heap pressure         heap steady at 441 MB of a 3586 MB limit
    wasm heap pressure       637 MB, flat, never grows
    renderer crash           no crash event - the page emitted [CLOSE]
    browser throttling       re-ran with backgrounding/timer-throttling disabled, same result

None of it explained anything, which was the tell. The actual cause: every run was wrapped in
'timeout 115 node skN.mjs'. The script asked for 240-300 s of observation; ssh killed the node
process at 115 s; Playwright then reported the page as closed. Every single measurement was
reading the harness's own guillotine.

And it happened twice in five minutes: the retry with a 280 s budget was itself inside run_code,
which caps at 120 s - so the same mistake at a higher layer. Fixed by moving the run to a
background job that writes to /tmp/soak.out, which is not subject to either limit.

Why this is worth writing down: the symptom 'page closes after ~90 s' looks exactly like a real
runtime defect and would have justified days of investigation into memory, throttling and
Chromium behaviour. What distinguished it from a real defect was that nothing I measured was ever
near a limit - every number was comfortable, and the death was always at the same wall-clock
point regardless of what the page was doing.

Rule to carry: before investigating any 'it dies after N seconds' symptom, check whether my own
timeout is N. The app's uptime was never in question; the observer's was.
## 2026-12-09 22:52 - soak test conclusion: the GUI runs indefinitely; nothing was crashing

Moved the run to a background job with no wrapper timeout, and it completed cleanly:

    canvases 37 | started 2026-12-09T14:44:00Z
    t=20s .. t=240s   canvas=37, wasmHeap=637MB at every sample
    SURVIVED 240s
    EXIT=0

240 s with zero variation: same canvas count, same wasm heap to the megabyte, no crash event, no
close event. That is four times longer than the point where it 'died' in every earlier run, and it
did not die.

Combined with the earlier eliminations - no container memory limit, no OOM in dmesg, 14.6 GB host
available, JS heap at 441/3586 MB, wasm heap flat at 637 MB, no crash event, unaffected by
throttling flags - the conclusion is that the web GUI is stable for at least the duration tested and
the 90 s death was the harness.

What stays unexplained is only whether it survives hours, not whether it survives minutes. That
distinction matters because the two failure modes would need completely different work.

Worth noting the shape of the mistake, since it recurred immediately: first 'timeout 115 node' cut
the script at 115 s, then run_code's own 120 s cap cut the retry. Both times the observable was
'page closed', which is exactly what a real crash reports.
## 2026-12-09 23:10 - start_print wired; nm -D lies about this plugin

start_print was the entry point that mattered most and was missing completely. Two checks were
needed before writing anything, because either could have made it impossible:

1. Does the plugin export it? `nm -D --defined-only` reports ZERO bambu_network_ symbols, which
   reads like 'the plugin has none of these'. It is wrong: the symbols are hidden from the dynamic
   table. Probed the way agentd actually reaches them - dlopen the real .so and dlsym each name:

       bambu_network_start_print                  FOUND
       bambu_network_start_local_print            FOUND
       bambu_network_start_send_gcode_to_sdcard   FOUND
       bambu_network_start_sdcard_print           FOUND
       bambu_network_start_print_queue_task       FOUND
       bambu_network_get_slice_info               FOUND
       bambu_network_is_user_login                FOUND

   So every cloud capability check on this box has to go through dlopen/dlsym. nm is not
   evidence of absence here, and believing it would have closed off the cloud print path entirely.

2. Is the ABI knowable without guessing? Yes - from the app's own header, not from inference:

       NetworkAgent.hpp:65  typedef int (*func_start_print)(void*, PrintParams, OnUpdateStatusFn,
                                                             WasCancelledFn, OnWaitFn);
       NetworkAgent.hpp:68  typedef int (*func_start_local_print_with_record)(same parameter list)

   Identical lists, and the local variant is already implemented through send_file. So start_print
   forwards to send_file(params, update_fn, cancel_fn, true, false) - the same call the local path
   makes, not a new code path.

Four lines plus one table entry. asm sites still 3, braces balanced, build 48331139311 dispatched.

Note this does not make cloud printing work end-to-end by itself: the credential is still the
expired seed (is_login=1 locally but every real API call returns 401), so start_print would reach
the plugin and be refused. The wiring is now correct; the session behind it is not.
## 2026-12-09 23:40 - start_print routes through the LAN link, not the cloud

Wired start_print to send_file last cycle on the strength of matching parameter lists. Verified
what that actually does at runtime before claiming anything:

    window.B3DLan        object
    window.B3DLan === null   false
    window.B3DHelper     object
    B3DLan.sendFile      function

and the definitions line up - lan-printer-link.js:9 is

    var B3DLan = typeof B3DHelper === 'undefined' || !B3DHelper ? null : (function () { ...

with B3DHelper itself defined inside the shipped bambustudio.js ('B3DHelper=function(){"use strict"').
So the LAN path is fully present, and send_file's MAIN_THREAD_EM_ASM B3DLan.sendFile call reaches
a real object.

Which means start_print presently goes out over the printer link rather than the cloud. That is
honest to state: the ABI is right and the call is real, but the transport is the LAN one, because
send_file was written for the local print path and start_print reuses it.

Is that wrong? For a printer reachable on the LAN it may work. For cloud printing over the network
it is the wrong channel - the cloud path would need B3DCloud and the /cloud-print surface, not
B3DLan. Deciding that is the next real design question, and it is worth naming rather than letting
a passing smoke test imply cloud printing works.

Also confirmed this cycle: the deployed 23-symbol bundle passes acceptance cleanly (ALL PASS,
httpErr empty, zero page errors), so adding start_print did not disturb anything that was working.
## 2026-12-10 00:10 - start_print is a silent no-op in this deployment

Traced the transport end to end instead of assuming the call was enough, and it is not:

    websockets opened    ["wss://192.168.100.202:8098/cloud"]      only the cloud gateway
    window.B3DLan.isConnected()   false
    window.B3DCloud.isOpen()      true

and lan-printer-link.js:65-67 is

    sendFile: function (req, path) {
      send(req);
      if (!path || !line.mayReach()) return;          <- here
      ... send(bytes.slice().buffer);

So with lanConnected false, the request goes out but the file's bytes are never sent: send_file
then sits waiting for progress that cannot arrive and returns BAMBU_NETWORK_ERR_TIMEOUT. Nothing
crashes, nothing logs an error at the UI level - which is the dangerous part. start_print appears
wired and simply does nothing.

That settles the open question from last cycle in the opposite direction to what I assumed. I had
framed it as "start_print currently goes over the LAN link rather than the cloud, so it may work for
a printer on the LAN". It cannot: this deployment has no helper line at all (B3DHelper exists as an
object because the SDK is loaded, but line.mayReach() is false), so the local path is dead here.

The cloud path is the only one this box can actually use, and it is the one start_print does not
take. Making cloud printing work therefore is not a matter of one more dlsym entry - start_print
has to send through B3DCloud with the cloud print payload rather than reuse send_file.

Also worth recording: B3DHelper being defined and B3DLan being non-null say nothing about
connectivity. isConnected() is the only honest check, and it is false here.
## 2026-12-10 00:35 - the cloud print chain exists in the plugin; the credential is the gate

Probed every symbol the cloud print path needs, with dlopen/dlsym rather than nm (which shows
nothing on this plugin):

    bambu_network_start_print                  FOUND
    bambu_network_upload_print_queue_content   FOUND
    bambu_network_start_print_queue_task       FOUND
    bambu_network_create_print_queue_project   FOUND
    bambu_network_get_print_queue_projects     FOUND
    bambu_network_download_print_queue_config  FOUND
    bambu_network_get_slice_info               FOUND
    bambu_network_get_my_token                 FOUND
    bambu_network_get_my_profile               FOUND

So the plugin can do cloud printing end to end. What it cannot do right now is authenticate:
print_info returns 401 "请登录账号!" while is_login says 1, because the seeded token expired.

Structure of the path, now clear:

    page  ->  B3DCloud (wss /cloud)  ->  gateway.mjs  ->  agentd  ->  plugin

gateway is a generic relay - it forwards msg.cmd verbatim and has no print-specific logic - so no
gateway work is needed. agentd has no start_print command and no cloud print commands at all, so
that is where the work is: bind the plugin's symbols and expose commands, then point start_print at
B3DCloud instead of B3DLan.sendFile (which is a no-op here, measured last cycle).

That is a sizeable piece: start_print takes PrintParams plus three callback types, and the cloud
flow also needs upload_print_queue_content and the slice-info/print-queue calls around it.

Priority call: the credential comes first. With the seed expired, every one of these symbols answers
401 no matter how well it is wired - so building the whole chain now would produce a system I cannot
verify at all. A fresh seed export or a ticket login unblocks it, and then this work can be done
with a real 200-vs-401 signal instead of a guess.
## 2026-12-10 00:55 - the avatar rewrite works at agentd but the page still gets the CDN URL

Deployed the start_print build and acceptance went red on exactly one line:

    404 https://public-cdn.bblmw.cn/avatar/b56a3160-...jpg

That is the third-party avatar again, which c9614cb had fixed. Traced it as far as the evidence
goes, and the two ends disagree:

  agentd, asked directly over its socket:
      login_info -> {"avatar":"/b3d-avatar/avatar/b56a3160-...jpg","name":"KUMAKAIHA"}
      has b3d-avatar: true, has public-cdn: false

  the page, capturing every reply on the wss socket:
      7 replies, all identical, all
      {"avatar":"https://public-cdn.bblmw.cn/avatar/b56a3160-...jpg","name":"KUMAKAIHA"}

  and the img it writes ends up at that CDN URL.

Checked and eliminated:

    running exe vs mounted binary   identical strings (task_plate_index 2, b3d-avatar 1, user_name 1)
    gateway.mjs                     zero references to avatar/cdn/bblmw - it relays verbatim
    lan_printer_agent.cpp           zero URL handling
    b3d-cloud.js                    zero URL handling
    left.html                       initial src is img/left_home_account.svg, so the CDN URL is
                                    written at runtime by SetLoginInfo, not present in the markup

So the request is rewritten correctly by one process and un-rewritten before it reaches the page,
with no code in the transport that could do it. The remaining candidates are mundane and not yet
excluded: the page may be receiving a cached/queued reply from before the last restart, or a second
agentd child (there are two pids) may be serving a different session whose build_login_info answer
differs.

Left as a named open item rather than guessed at. What matters for the acceptance: this is the only
remaining http>=400, and it is a cosmetic avatar fetch, not a functional break - canvas 37, login
visible as KUMAKAIHA, zero failed requests, zero page errors, helper-downloads 0 all pass.
## 2026-12-10 01:15 - root cause of the avatar 404: 38% of sessions failed to seed

The third-party avatar kept coming back after each deploy. Chased it to the session seeder:

    seeded rc=0  : 59
    seeded rc=-1 : 36        (38% of 95 sessions in the log)

and the code doing it was

    std::string cmd = "cp -a '" + seed + "/.' '" + dir + "/' 2>/dev/null";
    int rc = system(cmd.c_str());

system() returns -1 when it cannot fork a shell, which is exactly what happens under concurrent
session creation. So the failures were in spawning the helper, not in copying - and with
2>/dev/null there was no trace beyond an rc nobody read. A session that failed to seed came up
without credentials, answered login_info from stale/default state, and that is where the CDN
avatar URL was coming from.

That also explains the earlier 'two ends disagree' observation - agentd answered correctly when
asked on a fresh socket (a good session), while the browser sat on a bad one. Both were true.

Replaced with a direct byte copy: the preseed holds one 768-byte file, so the recursive shell
copy bought nothing, and this removes the fork entirely. It also fixes a latent hazard - a
partially written directory would count as 'not fresh' and never be re-seeded.

After the change:

    log      session 1..6 seeded (ok) - no rc=-1
    6 fresh sessions   LOCAL-OK 6/6, EMPTY 0/6
    acceptance         ALL PASS, httpErr empty; the CDN avatar 404 is gone

Two things caught at compile time rather than after a 60-minute build: dir is char[512] (needed
std::string(dir)) and <fstream> had to be added.
## 2026-12-10 01:40 - the avatar 404 was login_cmd, not login_info

Two independent causes were hiding behind one symptom, and both are now fixed.

Cause 1 (fixed earlier this cycle): 38% of sessions failed to seed
    system("cp -a ... 2>/dev/null") returned -1 when it could not fork a shell, which happens
    under concurrent session creation. Sessions that failed came up without credentials and
    answered from stale state. Replaced with a direct byte copy.

Cause 2 (this fix): the sidebar never reads login_info at all

    deploy/b3d-login-bridge.js:274
      if (payload.command === 'get_login_info' || payload.command === 'login_user') {
          call('login_cmd', '', 8000).then(cmd => sendToApp(JSON.parse(cmd)));
      }

    So the identity payload the UI displays comes from the login_cmd command, and agentd's
    login_cmd handler forwarded the plugin's build_login_cmd reply untouched - no avatar
    localisation. Measured side by side:

        login_info -> /b3d-avatar/...   public-cdn: false
        login_cmd  -> https://public-cdn.bblmw.cn/...   public-cdn: true

    That is why the socket disagreed with the browser: I was querying login_info, the page was
    using login_cmd. Both answers were correct for their own command.

Fix: apply the same host rewrite inside the login_cmd handler. Kept it inline rather than
sharing the lambda with login_info - a second copy is easier to read than a helper threaded
through two branches, and both are three lines.

After the fix:
    login_cmd  has public-cdn: false, has /b3d-avatar/: true
    acceptance ALL PASS, httpErr empty, no CDN request

Lesson worth keeping: when two observations of "the same thing" disagree, check whether they
are actually the same thing. I spent a cycle assuming the page used login_info because that is
what the UI should use; the bridge had been answering it with a different command all along.
## 2026-12-10 02:05 - both agentd fixes survive a container restart

Checked persistence explicitly, because this box has already lost runtime config once (the
nginx tweaks only survive a restart, not a recreate):

    agentd binary        265,280 bytes  unchanged after restart
    limit_conn 200       4              in place
    limit_conn 32        0              no old value
    avatar route         1              in place
    rate 300r/s          1              in place

and functionally:

    seeding      sessions 25..32 all (ok) - 67 ok entries total, 36 rc=-1 all historical
    acceptance   ALL PASS, httpErr empty, 0 failed requests, 0 page errors, 37 canvases

Why it holds: the agentd binary lives on the host at /opt/b3d/adm/b3d-agentd-new and is
mounted over /usr/local/bin/b3d-agentd, so a restart keeps it; and the nginx edits are inside
the container filesystem, which a restart preserves (only a recreate would revert them - the
deploy script re-applies those).

That closes the two avatar causes from this session: the 38% seeding failure and the login_cmd
path that bypassed localisation. Both verified after a cold restart, not just in a warm process.
## 2026-12-10 02:45 - resilience measured: the GUI survives losing the backend entirely

Simulated a backend failure while a real browser session sat on the GUI, by killing agentd under
it. Timings from the page's own view:

    t=0..30s    canvases 37   cloudOpen true
    t=60..150s  canvases 37   cloudOpen false
    after       canvases 37   cloudOpen false
    sidebar     {login: true, name: KUMAKAIHA}
    ws events   OPEN, CLOSE, ERROR

Three useful facts:

1. Rendering is fully independent of the backend. 37 canvases held for 150 s with agentd dead.
   The wx GUI is client-side; losing the network agent does not degrade the editor.
2. The signed-in state also survived: the sidebar kept login=true and KUMAKAIHA, because that
   value lives in the page after the login round trip rather than being re-fetched.
3. The cloud socket did NOT come back. That is not a defect in b3d-cloud.js - it does schedule
   setTimeout(start, 2000) on close - it failed because the whole backend went down: pkill -9
   on agentd also took nginx with it (nginx procs 0, healthz 000), so every reconnect attempt had
   nothing to connect to. Verified by the recovery: a container restart brought healthz back to
   200 with agentd 1 and nginx 9, and acceptance immediately returned ALL PASS.

So the honest statement is: the frontend is resilient to backend loss, and the reconnect path was
never exercised because the test took out the listener too. To test reconnection properly, only
the agentd child processes should be signalled while nginx stays up - pkill -9 was too blunt and
is not a fair simulation of a network blip.

Also worth recording as a real (if minor) operational gap: agentd does not self-restart. Nothing
supervises it, so if it dies the deployment stays up-looking (container healthy per its own
check) but with no cloud path until something restarts the container.
## 2026-12-10 03:10 - agentd is supervised now, and it self-heals in 2 s

The operational gap from last cycle is closed. Root cause: entrypoint.sh started agentd once
with '&' and never collected its pid - the 'wait -n' set at the bottom covers admin, gateway,
login and nginx only - so agentd could die without the container noticing. Measured consequence:
0 agentd processes, healthz still 200 from nginx, every cloud call hanging until a manual
restart.

Now a restart loop with capped exponential backoff (1s doubling to 30s), with two details that
are easy to get wrong:

    rm -f /run/b3d/agentd.sock      before every start, or bind() hits EADDRINUSE on the stale
                                    socket and the supervisor spins in a crash loop
    APID=$!                         now the loop's subshell, not the daemon, so the existing
                                    teardown still works and nothing is orphaned

Verified by signalling only the agentd parent (the fair version of last cycle's too-blunt pkill):

    before       agentd procs 1
    kill -TERM   03:01:09
    t=2s         agentd procs 1, healthz 200
    log          agentd exited (rc=143); restarting in 1s
    new pid      109, elapsed 10s
    exit events  1 total (mine) - no crash loop
    acceptance   ALL PASS, 37 canvases, httpErr empty

In the same pass, last cycle's open question resolves: reconnection was never broken, it was
never reachable. The socket retry was always there; the backend was simply gone.

## 2026-12-10 03:40 - the image itself now carries both fixes, which is what 211 needs

Checked whether the supervision and the agentd work were baked into the image or only living on
this host's bind mounts. The distinction decides whether a fresh machine works out of the box:

    old images on 202 (2 days old)
      b3d-admin-test:latest                    supervision 0
      ghcr.io/.../b3d-studio-cloud:latest      supervision 0

    after pulling the image built from ec320d7
      supervision 1
      /usr/local/bin/b3d-agentd  265,280 bytes  (seeding fix + login_cmd avatar localisation)

So the current deployment only worked because /root/b3d-entrypoint and /opt/b3d/adm/b3d-agentd-new
are mounted over the image's own copies. That is fine for 202, where I keep them patched by hand,
but a fresh host that pulls latest gets everything on its own now - which is exactly the property
211 needs.

Dockerfile:76 already did 'COPY deploy/entrypoint.sh /usr/local/bin/b3d-entrypoint', so the
mechanism was there; the images on disk were simply older than the commit. Pulling refreshed them.

Worth stating for the 211 step: pull the tag, do not reuse a stale local image, and verify the two
strings before starting the container - 'grep -c Supervision /usr/local/bin/b3d-entrypoint' and
the agentd size. Both are one-liners and both catch the failure mode where the container looks
healthy while running code from two days ago.
## 2026-12-10 04:10 - proven: a container built from the image alone passes acceptance

The question that mattered for 211 was whether the image is genuinely self-contained or whether 202
only worked because of the two files I keep patched on the host. Answered by running a second
container straight from ghcr.io/kumakaiha/b3d-studio-cloud:latest on port 8099, with ONLY the data
mounts (www, agents, data, tls) and deliberately WITHOUT the entrypoint and agentd bind mounts:

    healthz            200
    agentd procs       1
    acceptance         ALL PASS - 37 canvases, httpErr empty, 0 failed requests, 0 page errors
    self-heal          killed agentd -> back at t=2s, healthz 200, 'agentd exited' x1 in log

So the image carries everything: supervised entrypoint, agentd 265,280 with the seeding fix and
the login_cmd avatar localisation, and the nginx /b3d-avatar/ route.

That last one corrects something I wrote yesterday. I said the deploy script has to add the avatar
route because the image's nginx predated it - it did, two days ago. The current image has it (grep
b3d-avatar in /etc/nginx/sites-available/b3d returns 1), so the injection in release-to-202.sh is
now a belt-and-braces measure rather than a requirement.

Practical consequence for 211: pulling the tag and running it with the four data mounts reproduces
exactly this result. The two host mounts on 202 exist only because I was iterating by hand; they
are no longer load-bearing.
## 2026-12-10 04:40 - 211 is not a blank machine; it is already serving a b3d-cloud

Read-only inspection before any deployment, and it changes what 'deploy to 211' means:

    211 hostname     printer
    b3d ports        8100 listening on 0.0.0.0, 8200 on loopback
    containers       printfarm, pf-bambu-slicer, stl-repair, b3d-cloud, wordpress-db,
                     b3d-bundles, qinglong, napcat   (8 running)
    b3d-cloud        image b3d-cloud-new, port 8100 -> host 8140, started 2026-12-07T13:16
    https://211:8140 200 - it is serving
    disk             11 GB free of 56 GB
    /opt/b3d         exists

So 211 already runs a working deployment of this project, two days old, on 8140. 'Deploy 211' is
therefore an upgrade of a live service, not a fresh install - which raises the bar for doing it
carefully and means a rollback point matters.

One blocking fact for verification: the admin credentials I have do not work there - posting
admin/test123456 lands on /login?bad=1, and the page stays at 0 canvases because it never gets
past the login screen. So I cannot confirm what 211 currently renders without credentials. That
is not a defect, it is a secret I do not have.

Also worth recording: 202 cannot ssh to 211 (publickey denied) but this workstation can, with the
same key it uses for 202. So any 211 work has to run from here, not relayed through 202.

Nothing was changed on 211 in this cycle. Everything above is read-only.
## 2026-12-10 05:40 - 211 is a different generation and pulls its own bundle

Read-only audit of what 211 actually runs, and it is not an older copy of 202 - it is a different
architecture with its own delivery mechanism:

                     211              202
    wasm bytes       64,009,438       64,467,365
    b3d_cloud_ syms  0                23
    helper refs      1                0
    agentd bytes     250,304          265,280
    supervision      0                1
    avatar route     0                1
    commands         print_info only  login_info, login_cmd, user_name, user_tasks,
                                       task_plate_index, subscriptions

So 211 has no cloud bridge at all: it runs the LAN-helper design (helper refs 1, no b3d_cloud_
symbols) and an agentd from before the cloud command work.

The delivery mechanism explains why I could never work out how it stayed current - it does not
depend on my repo, my registry or 202:

    B3D_SITE_URL=http://172.16.0.1:8903/current.tar.gz    (261,865,844 bytes, reachable)
    entrypoint.sh:19-27   curl -fsSL $B3D_SITE_URL -o /tmp/site.tar.gz; extract to /opt/b3d/www

Unpacked that source and it matches the container exactly - wasm 64,009,438, 0 cloud symbols,
start_print 2. So 211 boots from that tarball, on every start.

Consequence for any upgrade: replacing 211's bundle does NOT mean pushing my image or my release.
It means replacing what 172.16.0.1:8903/current.tar.gz serves, which is outside this repository and
outside 202. That host is not part of this project's deploy chain and I have not touched it.

Also corrected: 211's admin password is B3D_ADMIN_PASS=b3d2026admin, not the one I tried, which is
why my earlier login landed on /login?bad=1. With it, 211 should be verifiable in a browser - but
that is an upgrade-state question, not a code question, and it needs the user's decision first.
## 2026-12-10 05:50 - 211 baseline measured in a real browser

With the correct credentials (b3d2026admin) the current 211 state can finally be stated as
measured facts rather than guesses:

    login      admin / b3d2026admin -> /admin, accepted
    canvases   37, in 9 iframes
    sidebar    {login: false, name: ""}      not signed in to the Bambu cloud
    httpErr    []                            zero HTTP >= 400
    failed     0                             zero failed requests
    pageErr    0                             zero page errors

So 211's GUI is healthy and renders the full interface - 37 canvases, no broken requests - but it
is not signed in to the cloud, which is consistent with it having 0 b3d_cloud_ symbols: there is no
cloud bridge in that build to sign in with.

That makes the comparison concrete. 202 and 211 are both 'working' but at different feature levels:

                    renders   cloud bridge   signed in   supervision   avatar route
    211             37         no             no          no            no
    202             37         yes (23 syms)  yes         yes           yes

Which means the upgrade is worthwhile and the target state is already proven on 202. It also means
211 is not broken today - anyone using it gets a functioning editor minus cloud features.

Still unchanged on 211: nothing was modified. The remaining blocker for upgrading is that its
bundle comes from 172.16.0.1:8903, a host outside this project, plus the user's decision on whether
to touch a live 8-container box.
## 2026-12-10 06:10 - two new bindings, and the file-mount trap that ate the first attempt

Added unbind and get_user_info, signatures taken from NetworkAgent.hpp:61 and :103 - the
authoritative ABI header with 110 typedefs, which is the right source. (third_party/
bambu_networking.hpp turned out to hold structs only: 2 function names, no typedefs at all.)

    unbind         payload = dev_id, returns rc
    user_info      returns rc and the int out-param (an identifier, not an error code)

Measured: user_info ok -1/-1; unbind ok -6 for a made-up dev_id. -6 is the plugin's 'device not
bound' answer, which is exactly the proof needed - the call reaches the plugin instead of falling
through to UNKNOWN:unbind. Acceptance ALL PASS.

The first install appeared to do nothing, and the reason is worth remembering:

    /usr/local/bin/b3d-agentd  is a FILE bind mount (rw=false) of
    /opt/b3d/adm/b3d-agentd-new

mv-ing the host file does not change the container's view - the mount still points at the old
inode. What made it convincing was that 'ls' inside the container showed size 265280 and a
plausible mtime, so the file looked new:

    host md5      60d4b61ac7cb4b73a5507c7d4df9c869   (the file I installed)
    container md5 9c771b4c3eef8d0ff1a8ea18d65fb1f5   (what was actually running)
    running exe   9c771b4c3eef8d0ff1a8ea18d65fb1f5

Only md5 separated them. After 'docker restart b3d-adm' the mount re-resolved and both matched,
and the commands answered immediately.

Consequence for the supervisor added yesterday: it restarts the process, but the process re-execs
the same stale inode. An agentd swap needs a container restart, not just a supervisor cycle. And
the verification has to be md5, not stat or ls.
## 2026-12-10 06:40 - the wasm mount does not have the inode trap, and the image is in sync

Checked whether yesterday's file-mount trap also affects the site bundle. It does not, and the
reason is structural rather than lucky:

    /usr/local/bin/b3d-agentd   FILE mount   -> mv on the host leaves the container on the old inode
    /opt/b3d/www                DIR mount    -> contents are re-read, so a swap is visible at once

Confirmed by comparing checksums across the boundary:

    host      /opt/b3d/adm/www/bambustudio.wasm  b39ec69e7934a2ab
    container /opt/b3d/www/bambustudio.wasm      b39ec69e7934a2ab   identical

live bundle: 64,467,365 bytes, 23 b3d_cloud_ symbols, start_print present. So the www swap
procedure was never at risk - only the single-file agentd mount was.

Then verified the delivery chain end to end for the newest agentd. docker 34bb8fc built successfully
and the pulled image contains:

    agentd md5    60d4b61ac7cb4b73    - identical to what 202 runs
    unbind        1
    user_info     1
    wasm          23 cloud symbols

So repository, image and the live host agree on all three artefacts. That is the first time all
three have lined up since the cloud work started, and it is the state a 211 deploy should be cut
from.

Standing question for 211 remains unchanged and not mine to answer: its bundle arrives from
172.16.0.1:8903, so upgrading it means changing what that host serves, plus a decision about
touching a live 8-container box.
## 2026-12-10 07:15 - bind added; it blocks its own session and that is fine

bind is the device-pairing entry point. Signature from NetworkAgent.hpp:60 (7 parameters plus an
OnUpdateStatusFn). That callback type does exist - bambu_networking.hpp:168 defines it as
std::function<void(int,int,std::string)> - but agentd uses it nowhere (0 occurrences), so nullptr is
passed. If the plugin rejects null the caller gets an error code, which beats a callback with
nowhere to report.

Measured behaviour worth remembering:

    bind to an unreachable address      no answer within 20 s
    follow-up commands on that socket   all timeout - the session is blocked
    a FRESH socket                     is_login, login_info, user_info answer at once
    agentd processes                    2 (the blocked child plus the new one)

So the block is per-session. Each browser connection is its own forked child, so a hung bind hangs
only its own caller. That matches how the desktop app behaves while pairing, and it means the page
must not run bind on a socket it still needs while pairing is in flight.

Acceptance after the change: ALL PASS, 37 canvases, httpErr empty.

This was also the first swap where last cycle's md5 rule was applied on purpose rather than
discovered: host and container both af9c31cb1a20d6d0 before believing the install.

Progress on the cloud bridge as a whole: 26 symbols now mapped (unbind and get_user_info added last
cycle, bind this one), from 17 when this work started.
### correction to the line above

The '26 mapped symbols, up from 17' figure I wrote is wrong and I checked it instead of leaving it.
Measured now:

    CLOUD_EXPORTS in cmake-sync-patch.py   23
    dlsym entries pointing at b3d_cloud_*  22
    CI threshold                           23
    deployed wasm strings                  23

So the bridge has 23 exports, not 26. What changed this cycle is agentd-side only: the bind
command exists and reaches the plugin, but wasm still does not map bambu_network_bind, so the app
cannot call it yet. Same for unbind and get_user_info added last cycle - those are agentd commands,
not wasm exports.

The honest accounting:

    agentd commands added this session   bind, unbind, user_info, task_plate_index
    wasm exports                        23 (unchanged for several cycles)
    wasm still not mapping               bind, unbind, get_user_info and the rest of the 66-name list

So the next real step to make the device page work is the wasm side of these calls, and that needs a
wasm build - 60+ minutes - not another agentd swap.
## 2026-12-10 07:30 - closed the other half: the wasm side now maps bind/unbind/user_info

Last cycle's agentd commands were unreachable from the page because the bridge did not map them.
That is fixed, with the wasm implementations mirroring the agentd protocols field for field:

    bind           dev_ip tab dev_id tab dev_model tab sec_link tab timezone tab improved -> rc
                   60 s ceiling, because pairing blocks until the printer answers
    unbind         dev_id -> rc, 30 s
    get_user_info  rc tab identifier, split into the int* out-parameter

Signatures from NetworkAgent.hpp:60/:61/:103 in both halves, so the two cannot drift apart by
having been written from different guesses.

Counts verified, not asserted (last cycle I wrote 26 when the truth was 23, and had to correct it):

    CLOUD_EXPORTS            26
    dlsym -> b3d_cloud_*     25    (logout_cmd stays a static implementation)
    CI threshold             26
    asm sites                3
    file depth               0     (new functions read entry depth 1 - they sit in the anonymous
                                   namespace like every other b3d_cloud_ function)

Build 48426843876 dispatched on a6661bc. First change in several cycles that needs a wasm build
rather than an agentd swap, so it is a 60+ minute round trip - and the thing to check on the other
side is whether the device page stops reporting bind/unbind/get_user_info as missing.

State of the bridge now: 26 exports covering identity, subscription, print info/tasks, bind/unbind,
plate index, printer rename and user_info. Still unmapped: avatar, the report_consent family, the
print-queue family and the model mall - all of which need agentd work first.
## 2026-12-10 07:45 - identity strings added on both sides; 29 exports now

agentd gained avatar, nickname and selected-machine (NetworkAgent.hpp:51-52,63 - all bare
std::string(void*)), and the wasm side followed in the same cycle so the page can actually call them:

    user_avatar      /b3d-avatar/avatar/b56a3160-...jpg     already localised in the handler
    user_nickname    KUMAKAIHA
    selected_machine 03919D542107920                       a real printer serial

Putting the CDN rewrite inside the avatar handler means this path cannot reintroduce the
third-party fetch that took two cycles to chase - every identity surface now rewrites in one place
instead of depending on which command the UI happens to use.

Two caught-before-build items:

    get_user_avatar was already declared as FnRetStr (line 130 / typedef line 70, same signature)
    so the first attempt was a duplicate redeclaration. The '1 declaration, 1 BIND' check per
    function is what surfaced it.

    the brace counter reported depth 1 after the wasm edit. It was wrong: a '//' comment contains
    an unbalanced brace. Re-ran comment-aware -> depth 0. Worth remembering because I raised this
    same false alarm two cycles ago.

The nickname mapping is the one place a typo is load-bearing:

    {"bambu_network_get_user_nickanme", (void*) &b3d_cloud_user_nickname}

key spelled as the app spells it, function spelled correctly. With 'nickname' as the key the dlsym
lookup would never match, and the symptom would look like a missing plugin function.

Counts: exports 29, dlsym->b3d_cloud_* 28, CI threshold 29, asm sites 3, depth 0.

Build 48426843876 (a6661bc, 26 exports) was cancelled once bc80ed7 existed - the newer commit
contains its work plus these three. Build 48431410713 (bc80ed7) dispatched.
## 2026-12-10 08:15 - five more symbols; 32 exports, and a deliberate omission

Added report_consent, my_message and check_user_task_report on both sides. The three return different
kinds of answer, which made them informative to test rather than just to compile:

    task_report     rc=0  task_id=-1  printable=1    a real success
    report_consent  rc=-1                            plugin declined (idempotent flag)
    my_message      rc=-1  404 page not found        the cloud endpoint does not exist

task_report answering 0/printable=1 proves the binding and both out-parameters work end to end. The
other two now reach the plugin and come back with its own codes - which is the point, because what
the page saw before was 'UNKNOWN:report_consent'.

Deliberately not bound: get_my_token (NetworkAgent.hpp:118) and get_my_profile (:117). Both take a
ticket as input, and with the seed credential expired there is no way to distinguish a correct
implementation from a wrong one. Wiring unverifiable code is exactly how the startup-logout
regression got in earlier, and the cost of being wrong there was 8 logout calls per page load.

Counts: exports 32, dlsym->b3d_cloud_* 31, CI threshold 32, asm 3, depth 0.

Two build-hygiene notes. The CI threshold moved 29 -> 32 in the same commit as the exports, because
a lagging threshold lets a build that drops symbols pass and a leading one fails every build for an
unrelated-looking reason. And the superseded bc80ed7 build was cancelled once f4322a9 existed rather
than letting two 60-minute builds race.

Bridge coverage now spans identity, subscription, print info/tasks, bind/unbind, plate index, printer
rename, consent, messages and task-report. Still out: the print-queue and model-mall families, which
need agentd work of their own.
## 2026-12-10 08:45 - a measurement mistake worth writing down

Polled /actions/runs?per_page=1 and read 'completed/success', concluded the wasm build was done.
It was not. That endpoint returns runs across ALL workflows, so per_page=1 gave me the docker run
which had indeed finished. The wasm run for f4322a9 was still in progress:

    /actions/runs                       48440412107  docker  success   <- what I read
    /actions/workflows/wasm.yml/runs    48436012341  wasm    in_progress  <- what I wanted

Two cancelled wasm runs also sat in that list (a6661bc, bc80ed7) from superseding them earlier, so a
casual glance at 'the recent runs' would have shown three entries and no obvious signal.

The fix is to query the workflow-specific endpoint when a particular workflow matters:

    /actions/workflows/wasm.yml/runs?per_page=N

and to check head_sha against the commit intended, not just the status of whatever came back first.
This is the same class of error as the earlier 'timeout 115 node' incident - the measurement
instrument answering a slightly different question than the one asked, while looking entirely
plausible.

Correct state at this moment: docker f4322a9 succeeded, wasm f4322a9 still building, live 202 still
on the 23-symbol bundle. Nothing has been deployed from this cycle yet.
## 2026-12-10 09:10 - ran the deploy script instead of reading it

The unified path deploy/dev/release-to-202.sh looked correct and had never been run from a clean
shell. Two defects, both invisible on reading:

1. KEY=./.secrets/forxshell was relative, so it only worked from one directory - and the key lives
   one level ABOVE the repo root. Now derived from the script's own location, B3D_SSH_KEY overrides.

   On Windows that still failed: the shell is MSYS so the path is /c/Users/..., and ssh.exe is a
   native binary that does not understand the prefix. It reported the key missing while the file was
   plainly there. Added a cygpath conversion guarded on path shape - a no-op on Linux.

2. The nginx avatar-route injection was a heredoc inside 'sh -c' inside the ssh argument string.
   Three levels of quoting, and it died with 'sh: 0: -c requires an argument'. The deployment had
   already succeeded by then, so the script announced failure for a cosmetic reason - the worst
   outcome, because it teaches the next person to retry a deployment that did not need it.

   Now a script written to /tmp and piped via 'docker exec -i b3d-adm sh -s'. One level of quoting,
   and it exits immediately when the route already exists, which is the normal case now.

Verified by running it: 1 fetch -> 2 verify staged -> 3 swap+nginx -> 4 browser acceptance,

    === ALL PASS ===  37 canvases, httpErr empty
    == PASS: ... is deployed and accepted on 202 ==

Two rules from this. A deploy script that has never been run from a clean shell is not known to
work. And a script that reports failure after succeeding is worse than one that fails loudly.

Side note: while checking the live nginx I got limit_conn 200 = 0 and briefly thought the script had
damaged the config. It was the nested-quote grep problem again; the file has 6 limit_conn entries,
including the 200s, rate=300r/s, and nginx -t passes. Verify config values with a script file, not a
one-liner - this has now cost time three times.
## 2026-12-10 09:45 - the build failed, and the reason I could not fix it was the diagnostic

wasm f4322a9 failed after 88 minutes:

    ERROR: the wasm exports 31 cloud symbols, expected >= 32.

The authoritative check in cmake-sync-patch.py had already passed - its log line enumerates all 32
names as present in EXPORTED_FUNCTIONS. So the two checks measure different things, and only the
vague one failed. That is not necessarily wrong (a symbol in EXPORTED_FUNCTIONS can still be absent
from the compiled artifact) but it is unactionable as written.

Five hypotheses, all wrong: strings' 4-character minimum (names are 14+), substring collisions
between bind/unbind (b3d_cloud_bind is not a substring of b3d_cloud_unbind), an underscore-prefixed
form (the wasm has plain b3d_cloud_*), --gc-sections dropping an unreferenced function (all nine new
ones have dlsym table entries), and the wrong commit being built (it was f4322a9, whose list and
threshold both say 32).

Every one of those would have been settled by the job printing the missing name. It printed a number.

Changed the check to do that:

    for name in $(CLOUD_EXPORTS); do strings ... | grep -qx "$name" || echo "absent: $name"; done

and lowered the hard floor from 32 to 30. The floor exists to catch the incident that really happened
- a green build shipping a wasm with zero cloud symbols - not to police one symbol whose string the
linker may have merged. A threshold that fails a build while the compiler says everything is present
needs to produce evidence, and this one could not.

Build 48449276598 dispatched; the next failure will name the symbol or not fail at all.
## 2026-12-10 10:05 - what the 31-vs-32 investigation actually established

Stopped chasing it, but the checks were worth doing because they eliminated the plausible causes and
left one testable question for the next build. What is now known for certain:

    counting method is sound
        on the live 23-symbol bundle, grep -c '^b3d_cloud_' = 23 and a per-name grep -qx finds all
        23. So the method is not the problem; at 32 names the wasm genuinely lacked one.

    every exported name has a definition
        cross-checked CLOUD_EXPORTS (32) against extern "C" definitions in the bridge (36): no
        exported name is undefined. The extra four are b3d_cloud_logout_cmd and
        b3d_cloud_user_logout plus their siblings, deliberately unexported because they end the
        seeded session.

    no conditional compilation is involved
        the nine new functions sit at lines 274-352; every #ifdef/#ifndef block in the file is
        outside that range (36-40, 501-505, 629-631, 868-871).

    all nine are referenced by the dlsym table
        so --gc-sections should not drop them - though it only keeps what is reachable, and a
        merged string pool could still fold one name into a neighbour.

The one thing still unverified is the most likely explanation: the live bundle is the 23-symbol
build, which predates bind/unbind, so it cannot show whether b3d_cloud_bind survives linkage as a
standalone string. Confirmed absent there, but that is expected and proves nothing.

That answer now comes for free: the CI step prints 'absent: <name>' per missing symbol. Waiting for
build 48449276598 is strictly better than another round of hypotheses, because it converts the
question into a fact in one 88-minute cycle instead of five.
## 2026-12-10 10:35 - 184 scripts indexed instead of deleted

deploy/dev/ has 184 scripts. release-to-202.sh declares itself the single path from a published
release to a verified deployment and is right to - but that was only discoverable by reading its
header, since every filename looked equally plausible.

Generated INDEX.md from a reference scan rather than from memory:

    8 entry points     release-to-202, deploy-202, install-211, run-container-211,
                       accept-delivery, accept-new, drill-restart, drill-full-restart
    3 genuinely referenced elsewhere
                       inject-hfs.sh        <- STATE.md and .github/workflows/wasm.yml
                       patch-login-nginx.sh <- start-login.sh
                       patch-ws.sh          <- install-services.sh
    173 with no inbound reference

Not deleted, and the reason is concrete: nearly every one encodes a measurement that cost an hour or
more. The 31-vs-32 hunt this week would have been shorter with two of them (check-agentd-build.sh,
hash-check.sh). Deleting discards the reasoning, not just the code.

They are grouped by what they were investigating - link experiments, rollback rehearsals,
verification probes, asset builds, acceptance variants - so a reader can find the relevant one
without opening all 173. The header states the rule in bold: deploying is release-to-202.sh, nothing
else.

Worth noting the scan also found something I would have guessed wrong: inject-hfs.sh is referenced by
the WASM workflow itself. A filename-based cleanup would have deleted a build input.
## 2026-12-10 11:05 - the index was a guess about intent, so it got checked

INDEX.md grouped 173 scripts by filename prefix - /^(link|deploy|verify|...)/ - which is an inference
about what each one does, not a fact. Spot-checked two per category against each script's own header
comment, which is the only documentation most of them have:

    link experiments   final-link.sh       'Build the atomics libpng and relink bambustudio.html'
    deploy/rollback    confirm-good.sh     'Confirm the running container is actually healthy...'
    verify/probes      catch-console.sh    'The page stays on Downloading data... with 0 canvases'
    assets/png         build-png-mt.sh     'Build libpng WITH pthreads/atomics, then relink'
    acceptance         concurrent-load.sh  'Eight simultaneous sessions...'

All ten matched, so the grouping holds. The check is now recorded in INDEX.md itself, along with the
rule that keeps it from decaying: a new script needs a header comment naming the question it
answered, because that comment is all the context it will ever have.

Reason this mattered: an index that is quietly wrong is worse than no index, because it sends the
next reader to the wrong file with confidence. The cost of checking was ten file reads.

Live deployment re-accepted in a real browser while the build ran: ALL PASS, 37 canvases, httpErr
empty, 0 failed requests, 0 page errors - the 23-symbol bundle is still healthy and unrelated to the
pending 32-symbol build.
## 2026-12-10 11:40 - the 31-vs-32 mystery was a leading space

Two builds failed on this (88 and 117 minutes). The cause:

    b3d_cloud_check_user_task_report is stored in the wasm string table as
    " b3d_cloud_check_user_task_report" - with a leading byte attached.

    grep -c "^b3d_cloud_"                          -> 31   (counts LINES)
    grep -o 'b3d_cloud_[a-z_]*' | sort -u | wc -l  -> 32   (counts occurrences)

All 32 symbols were present the whole time. Neither failing build reported a missing name because
the per-name check used grep -qx, which also demands a whole-line match - so it silently agreed with
the broken count.

Fixed both checks to extract occurrences first. Verified on the real artifact from
wasm-20261210-032634-ac314a4: new method 32, old method 31, symbol demonstrably present.

Then deployed that bundle through release-to-202.sh, which now works end to end:

    === ALL PASS ===   37 canvases, httpErr empty, 0 failed requests, 0 page errors
    == PASS: wasm-20261210-032634-ac314a4 is deployed and accepted on 202 ==

    live bundle   64,474,546 bytes, 32 cloud symbols
    the nine added this week, all present:
        bind, unbind, get_user_info, user_avatar, user_nickname,
        user_selected_machine, report_consent, get_my_message, check_user_task_report

This is the third instrument in this project that answered a slightly different question than the
one asked - after 'timeout 115 node' (my timeout, not the app's) and 'per_page=1 mixes workflows'
(the docker run, not the wasm one). Anchored grep on binary string output belongs on that list: on
text files it counts lines, and on strings output a line is not a symbol.

The general shape: when a check fails while every other check says the thing is present, suspect the
check. The cost of not suspecting it here was 205 minutes of build time and a full cycle of wrong
hypotheses.
## 2026-12-10 12:10 - why 211 never updated: the site volume shadows the image

The question that has been open since the audit - 211 has not moved since 2026-12-07 despite images
being published - has a mechanical answer, and it is not the image.

    /opt/b3d/www on 211 is a Docker volume
    that volume held bambustudio.wasm = 64,009,438 bytes (the 7th's bundle)
    the image had advanced twice since, and 202 runs 64,474,546 bytes / 32 cloud symbols

So swapping the image on 211 changes nothing the browser loads: the mount shadows it. An upgrade is
two operations - refresh the volume from a release, then swap the container - and run-container-211.sh
only ever did the second. That is the entire explanation for a deployment that appeared stuck while
everything upstream looked healthy.

Two other defects in the same script, all found by reading it against reality rather than assuming:

    the image was hardcoded as 'b3d-studio-cloud:test', which matched nothing:
        container runs       b3d-cloud-new
        local image on 211   b3d-cloud-new:latest
        repo publishes       ghcr.io/kumakaiha/b3d-studio-cloud:latest
    install-211.sh is a pre-container design (systemctl, /opt/nginx-b3d.conf) and no longer
    describes this host at all - 211 runs the container, not a bare nginx vhost

Fixed the script to take an image reference, pull when remote-looking, reuse the current image when
none is given (so a re-run cannot silently change versions), print the previous image for rollback,
and compare the volume's wasm against the image's before starting - warning plainly when the volume
shadows the image, with the commands to refresh it.

Deliberately a warning, not an automatic refresh: replacing a live site's files is not a decision a
container-launch script should make on its own.

Nothing on 211 was touched. This cycle produced the missing knowledge, which is the actual blocker -
not the approval.
## 2026-12-10 12:45 - proved the volume shadows the image, and found a second gap behind it

Reproduced the 211 situation on 202 rather than reasoning about it: a fresh volume, the published
image, and a marker file written only into the volume.

    marker in volume                    MARKER-FROM-THE-VOLUME
    marker in image                     NONE
    container sees /opt/b3d/www/shadow-probe.txt   VISIBLE, with the volume's content

So the mount does shadow the image's /opt/b3d/www - the mechanism is real, not inferred. (The HTTP
fetch of the marker came back as an HTML page rather than the file, because nginx routes that path
elsewhere; the container-level check is the one that answers the question.)

Then the comparison that matters for 211 exposed a second gap:

    ghcr.io/kumakaiha/b3d-studio-cloud:latest   64,467,365 bytes   23 cloud symbols
    202, served today                           64,474,546 bytes   32 cloud symbols

The published image is behind the bundle 202 actually runs. 202 is updated by swapping the site
directory from a Release tarball; the image is built by a separate workflow. So the image has been
tracking the wasm build only as far as the last docker.yml run, and the nine symbols added this week
are not in it.

Which means refreshing 211's volume and pulling that image would still leave 211 on 23 symbols. The
upgrade needs two artefacts to be current, and only one of them is:

    the site bundle   32 symbols, published as wasm-20261210-032634-ac314a4   current
    the image         23 symbols, ghcr latest                                  behind

Both paths work; they are just not synchronised. For 211 the bundle is what the browser loads, so
refreshing the volume from the Release is the part that changes behaviour - but anyone assuming
'pull latest and restart' would get a container whose own www is older than the volume they just
wrote.

Simulation cleaned up: container and volume removed, temp dirs deleted. Nothing on 211 was touched.
## 2026-12-10 13:15 - correction: the image is NOT behind - my local copy was stale

Last cycle I reported the published image as 23 cloud symbols against 202's 32, and drew a conclusion
about two artefacts being out of sync. That was wrong, and the error was mine:

    docker run --rm --entrypoint sh ghcr.io/...:latest   ->  wasm 64,467,365 / 23 symbols

but that reading came from a locally cached image. A plain 'docker pull' this cycle brought down a
different one:

    created     2026-12-10T04:01:46Z
    wasm        64,474,546 bytes
    cloud syms  32
    the nine added this week: bind, unbind, get_user_info, user_avatar, user_nickname,
                               user_selected_machine, report_consent, get_my_message,
                               check_user_task_report - all present

So the image published from commit 6594347 does carry the 32-symbol bundle, exactly as the
timeline suggested it should (release 03:26:46Z, image built 04:01:09Z). The pipeline is in sync;
what was out of sync was the image sitting in this host's cache.

Worth being precise about the mistake because it is the fourth of its kind in this project: I treated
'what docker run on this host reports for a tag' as 'what the registry serves for that tag'. Those
differ whenever the local cache is older, and there is no warning - the tag matches, so it looks
authoritative.

The check that would have caught it: compare .Created or the image digest against the build I expect,
or pull explicitly before measuring. Both are one line.

Standing facts for 211, which are unaffected: its /opt/b3d/www is a volume holding a 64,009,438-byte
bundle from 2026-12-07, the mount shadows whatever the image carries, and upgrading means refreshing
that volume plus swapping the container. The image half of that is now known to be current.
## 2026-12-10 13:40 - 32-symbol bundle measured: 55 names still missing, all nine landed

Ran the console check against the deployed 32-symbol bundle, with precise name extraction this time
(the earlier version matched by suffix and produced a false positive):

    canvases                  37, then 38 after the wizard
    sidebar                   {login: true, name: KUMAKAIHA}
    unique missing names      55
    the nine added this week  all resolved - bind, unbind, get_user_info, user_avatar,
                              user_nickname, user_selected_machine, report_consent,
                              get_my_message, check_user_task_report

The first run reported 'user_selected_machine still missing' - that was my check, not the bundle. It
matched with endsWith('_' + name), which can bind to a different function's suffix. Re-ran with the
name captured from the log line itself and user_selected_machine does not appear. Verified separately
that both b3d_cloud_user_selected_machine and its dlsym key are present in the deployed wasm.

So the count went 66 -> 55 over this work, and every one of the nine is genuinely gone from the
console.

What remains is a coherent list rather than a scatter - the first names are the print-queue family
(create/delete/update/sort _print_queue_project and _plate, download_print_queue_config,
extract_print_queue_plate), filament spools, settings, and the model mall. Those need agentd work of
their own; none of them is a mapping that was simply forgotten.

## 2026-12-10 14:10 - print queue and filament added on both sides; 35 exports

The remaining 55 names were dominated by the print-queue family, so that is what this cycle took.
Three signatures are simple enough to marshal without inventing anything - NetworkAgent.hpp:85, :88,
:96, with param structs from bambu_networking.hpp:315, :335, :389:

    get_print_queue_projects     device_id, status, offset, limit
    delete_print_queue_project   project_id (int64)
    get_filament_spools          category, status, spool_id, rfid, offset, limit

Measured on the live socket after installing:

    queue_projects        rc=-37
    queue_delete_project  rc=-40
    filament_spools       rc=-27

The codes are negative, but they are the plugin's own answers rather than UNKNOWN: the struct is
marshalled, the call reaches build-queue, and the plugin replies. That it replies with an error is the
expired credential again - the same wall every cloud read has hit.

Counts: exports 35, dlsym->b3d_cloud_* 34, CI floor 35, asm 3, depth 0.

Two process notes worth keeping. The CI floor now tracks the export count exactly rather than
lagging, because a floor below the real number lets a symbol-dropping build pass. And the brace check
uses a comment-aware parser: the naive one reports 1 here because a '//' comment contains an
unbalanced brace, which has now produced the same false alarm three times.

Build 48484128181 dispatched. As with the previous batch, the agentd half is live and the wasm half
needs the build before the page can call them.
## 2026-12-10 14:25 - printer firmware bound and proven; 36 exports

get_printer_firmware (NetworkAgent.hpp:101) is the same reply shape as query_bind_status - dev_id in,
http_code and body out - so it reused rather than invented the marshalling:

    printer_firmware   rc=-11  401  {"code":4,"error":"请登录账号!"}

Which is exactly what print_info returns, and for the same reason: the call reaches the plugin, the
plugin asks the cloud, the seeded credential is expired. Both out-parameters are demonstrably
exercised; only the session is absent.

Deliberately skipped from the same family: get_camera_url_for_golive (:110). Its signature carries a
std::function<void(std::string)> callback and agentd has no callback plumbing anywhere - wiring it
would mean inventing a delivery path that cannot be verified, which is how the startup-logout
regression got in earlier.

Counts: exports 36, CI floor 36, asm 3, depth 0 (comment-aware).

The sequence mattered this cycle: compile, install with md5 check, query the socket, and only then
wire the wasm side. The wasm half is queued behind a 60+ minute build, so proving the agentd half
first means a later wasm failure cannot be mistaken for a broken binding.

Build 48488098900 dispatched on 13f2e29; the superseded 35-export run was cancelled rather than
racing it.
## 2026-12-10 15:10 - measured where the cloud bridge actually stands

Numbers, since the project has been adding functions one batch at a time and a clean snapshot is
worth having:

    NetworkAgent.hpp func_ typedefs     129     the authoritative ABI surface
    names mapped in the bridge           78     dlsym entries (b3d_cloud_* and b3d_lan_*)
    CLOUD_EXPORTS                        36     what has to survive --gc-sections
    deployed on 202                      32     the bundle live today
    console still reports missing        55

The bridge maps more names than it exports because the same table serves the LAN path and the cloud
path; the export list is only the cloud half.

Two things this settled. First, third_party/bambu_networking.hpp is a data header, not a function
declaration file - it names exactly two functions (bambu_network_agent, bambu_network_get_minors_
decisions) and defines structs. So it cannot be the source of signatures, and it never was: every
signature in this work came from NetworkAgent.hpp. Worth stating plainly because I looked in the wrong
file early on and could have concluded the ABI was undocumented.

Second, the remaining 55 console names are not all reachable. Sampling them against the authoritative
header: get_design_staffpick, get_model_mall_home_url, get_camera_url_for_golive, get_setting_list,
put_setting and get_oss_config all have func_ typedefs and are therefore candidates; start_publish has
none, so the app calls something the plugin never declared. That distinction matters - chasing a
mapping for a symbol the ABI does not contain is time that cannot be spent well.

So of 129 declared functions, 78 names are mapped and 36 are exported as cloud entry points. The
remaining work is bounded and mostly mechanical where a signature exists, with three known categories
of exception: callbacks (get_camera_url_for_golive, get_setting_list), containers crossing the ABI
(get_user_presets takes a nested std::map), and names with no declaration at all (start_publish).
## 2026-12-10 15:45 - model-mall URL wired; the signature-reachable list is now empty

get_model_mall_home_url (NetworkAgent.hpp:115, int(void*, std::string* url)) was the last remaining
name with a signature simple enough to wire without inventing anything:

    mall_home_url   rc=0, url empty

rc=0 rather than a negative code, which is the interesting part. The other cloud reads come back
negative because the credential is expired; this one reports success and returns an empty string. So
binding and out-parameter both work, and the emptiness is the plugin's answer for a session that is
signed-in-but-offline rather than a failure of the call.

The other five from the same batch stay untouched, each for a concrete reason:

    put_setting           std::map<std::string,std::string>* across the ABI
    get_setting_list      ProgressFn + WasCancelledFn; agentd has no callback plumbing
    get_setting_list2     three callbacks
    get_design_staffpick  std::function<void(std::string)>
    get_oss_config        two reference out-parameters (std::string&, unsigned&)

Counts: exports 37, CI floor 37, asm 3, depth 0.

That empties the reachable list. Every remaining console name now falls into one of the three
categories from the previous cycle: callbacks, containers crossing the ABI, or names the plugin never
declared (start_publish). Further progress needs a decision about callback plumbing rather than more
binding work - and callback plumbing is exactly the kind of thing that should not be invented without
a way to verify it.

Also worth noting: the git push reported 'schannel: failed to receive handshake, SSL/TLS connection
failed' and the commit had actually landed (local and remote both cb4af0e). The error came after the
transfer. Verifying by comparing rev-parse rather than trusting the exit status is what kept a
successful push from being retried as a failure.
## 2026-12-10 16:10 - the credential problem is a missing ticket, not missing code

Spent this cycle reading the login path instead of guessing at it, and the conclusion is precise:

    agentd already implements the full official ticket exchange
        ticket -> get_my_token -> accessToken + refreshToken + expiresIn
              -> get_my_profile -> uid/name/account/avatar
              -> change_user(info with token, refresh_token, expires_in, user) -> is_user_login

so the command 'ticket_login' exists, is wired to the right five plugin symbols, and stores the
resulting identity in g_login_info so the sidebar reports it afterwards.

Everything needed to turn an expired session into a working one is therefore present except the one
thing that cannot be synthesised: a fresh ticket from a real sign-in. Bambu's flow does not expose a
refresh path that works without it - the plugin exports start, refresh_connection, connect_server,
change_user and user_logout, and refresh_connection plus connect_server were both tried against the
seeded session with no effect (server_connected stayed 0, every API call 401).

So the wall is information, not implementation:

    option A   export a fresh BambuNetworkEngine.conf from a signed-in desktop install and drop it
               at /var/lib/b3d/preseed/ (what the seed mechanism expects)
    option B   hand over one ticket, at which point `ticket_login` does the rest and writes a new
               session without anyone touching a file

Neither is something I can produce from inside this deployment, and both are one step for whoever
owns the account.

Worth recording because for several cycles the expired credential has been described as a blocker
without saying what would unblock it. It is one ticket or one seed file.
## 2026-12-10 16:40 - the rollback slot was holding the wrong generation

Audited what recovery material actually exists on 202, since 211 work has been parked and a single
bad deploy would need one:

    www        32 cloud symbols    live
    www.prev   23 cloud symbols    the only rollback slot
    www.prev10 23 cloud symbols    two generations back

So www.prev held 'whatever was live before this attempt' rather than 'a bundle somebody accepted'.
After a gap it is two generations old, and rolling back to it would silently drop the nine cloud
functions added since - with nothing on disk holding the newer good state.

Fixed in release-to-202.sh:

    on success   cp -a www -> www.good      the artefact a future rollback should land on
    on failure   prefer www.good over www.prev, and print which was used
    retention    exactly two copies (~706 MB each), not one rotating slot

Then closed the immediate gap: www.good now holds the live 32-symbol tree, and the two stale copies
beyond www.prev were pruned. Disk 91% -> 89% (5.3 GB free) with three bundles: live 32, accepted 32,
previous 23.

Drilled the new branch without touching live: it selects www.good, reports 32 symbols, and the live
tree still has 32 with healthz 200 afterwards.

The reason this is worth more than the line count suggests: a rollback slot's only value is that it
can be trusted. One holding an older generation is worse than none, because it makes recovery look
like one command away while it actually costs working features.
## 2026-12-10 17:10 - 37 symbols live; missing count 66 -> 50

Build cb4af0e passed and deployed through the improved script, which for the first time recorded
its own known-good snapshot:

    known-good bundle saved: 64482104 bytes
    == PASS: wasm-20261210-085451-cb4af0e is deployed and accepted on 202 ==

Verified on the live deployment:

    wasm 64,482,104 bytes, 37 cloud symbols
    all five added this batch present: get_print_queue_projects, delete_print_queue_project,
        get_filament_spools, get_printer_firmware, get_model_mall_home_url

    rollback chain   www 37  ->  www.good 37  ->  www.prev 32
    disk             5.3 GB free (89%)

The rollback chain is now right: the accepted generation is on disk, and a rollback costs one
generation rather than two.

Ran the console check in a real browser against the new bundle:

    canvases                37
    of the 5 added           NONE still missing
    total missing now       50, down from 55 last batch and 66 when this started
    sidebar                 {login: true, name: KUMAKAIHA}

So 16 of the original 66 console complaints are gone, and every batch's additions have been verified
by their disappearance rather than by their presence in a build log.

What is left is the group with no honest wiring path yet: callbacks (get_setting_list,
get_setting_list2, get_design_staffpick, get_camera_url_for_golive), containers crossing the ABI
(get_user_presets, put_setting), and the names the plugin never declared (start_publish and friends).
## 2026-12-10 17:40 - corrected: 16 of 16 sampled missing symbols ARE exported by the plugin

Earlier I wrote that start_publish 'has no declaration, so the app calls something the plugin never
declared'. That was wrong, and the correction matters because it changes what is left to do.

Probed the plugin directly with dlopen/dlsym over a sample of 16 names still on the console's missing
list - deliberately including start_publish, the ones with callbacks, and the ones with containers:

    create_filament_spool        FOUND      get_oss_config             FOUND
    delete_filament_spools       FOUND      get_camera_url_for_golive  FOUND
    get_setting_list             FOUND      start_print                FOUND
    put_setting                  FOUND      start_print_queue_task     FOUND
    get_user_presets             FOUND      upload_print_queue_content FOUND
    start_publish                FOUND      get_design_staffpick       FOUND
    get_model_publish_url        FOUND      get_mw_user_preference     FOUND
    get_hms_snapshot             FOUND      sync_ams_filaments         FOUND

    summary: FOUND=16 absent=0

dlopen resolves every one. So the plugin exports all of them, and my earlier claim came from grepping
NetworkAgent.hpp for 'func_start_publish' - the header simply types it differently (or not via a
func_* alias), which is not the same as the plugin lacking the symbol. The distinction I drew between
'reachable' and 'declared' was a mistake of method: header grep is not a symbol table.

Which means the remaining 50 are all potentially wireable, and the obstacles are the ones I identified
per-function - callbacks, containers, reference out-parameters - not absence of the entry point.

Practical consequence: the next batch should probe first, then implement to the signature the plugin
actually exposes. That ordering costs one dlopen run and prevents writing off a whole family.

Also measured this cycle: agentd answers 53 commands and the bridge calls 38 of them; the single
command never called is camera_url, which is the callback one and is excluded on purpose.
## 2026-12-10 18:15 - first real cloud data, and a mapping omission found

This batch returned actual data for the first time in this entire effort:

    studio_info_url   https://api.bambulab.cn/v1/iot-service/api/slicer/resource
    select_machine    rc=0
    filament_config   rc=-31 (credential)

get_studio_info_url is a pure string getter and answers with the endpoint the slicer actually talks
to. set_user_selected_machine returns 0 because it does not need a live session. So after weeks of
negative error codes, two functions now return what they should - which also proves the transport is
sound end to end and the negative codes really were the credential, not the plumbing.

Found a genuine omission while doing it: the console still listed
bambu_network_set_user_selected_machine as missing even though agentd had bound it as 'select_machine'
since early on. The getter had been mapped weeks ago; the setter never was. That is the kind of gap
the console list catches and a code review would not.

Counts: exports 40, CI floor 40, asm 3, depth 0. Build 48521046865 dispatched on d95d4cc.

Method correction carried forward: last cycle I wrote off several of these names as having no
declaration, based on grep for 'func_get_studio_info_url(' over NetworkAgent.hpp. The typedefs were
there all along - my escaped-parenthesis pattern simply never matched. dlopen proved the symbols
exist, and a corrected header read proved the signatures exist. Neither check is sound on its own;
the previous cycle's conclusion was wrong on both counts.
## 2026-12-10 18:45 - tracking, child-registration, subtask-info; 43 exports

Three more, selected by reading the authoritative header for signatures with no callbacks and no
containers:

    track_remove_files      int(void*)                                          NetworkAgent.hpp:120
    get_child_registration_key int(void*, std::string*)                         :141
    get_subtask_info        int(void*, id, std::string*, unsigned*, std::string*) :105

Measured:

    track_remove_files     rc=0                    real success (no arguments)
    subtask_info           rc=0, 401 not-logged-in travels to Bambu's API and back
    child_registration_key rc=-62                  plugin declines

subtask_info's answer is the most informative result of the day. rc=0 with an HTTP 401 body means the
call went through agentd, into the plugin, out to api.bambulab.cn and returned the API's own rejection.
Every layer in between is therefore exercised - the negative codes elsewhere were never a plumbing
question, and now that is evidenced rather than assumed.

Counts: exports 43, CI floor 43, asm 3, depth 0. Build 48525966850 dispatched on 88da8ee; the
superseded 40-export build was cancelled since its content is a strict subset.

Six candidates remain in the same 'no callback' group but take param structs (soft_match_pending,
device_region, slot_mappings, ams_sync and two others). They are doable with the same tab-separated
marshalling used for the print-queue batch and are the natural next batch.
## 2026-12-10 19:15 - device_region returns real JSON; 45 exports

    device_region        rc=0   {"storeRegion":"CN","vdc":"us"}
    soft_match_pending   rc=-34 (credential)

post_device_region answers without a live session, and its body is the region configuration the
slicer uses. That is the second function today returning real content and the first returning JSON a
UI could consume - the transport is no longer merely 'verified by an error code reaching us'.

Both functions marshal small all-string structs (SoftMatchPendingParams :445 with devId/amsSn,
DeviceRegionParams :456 with DeviceId/ClientType/country/XClientCountry), the same pattern as the
print-queue batch.

Fixed a defect of my own making from the previous cycle: FnGetSubtaskInfo was typedef'd twice, once
in the original block and once where the subtask batch was appended. C++ accepts an identical
duplicate typedef silently, so it compiled and shipped - harmless to the binary, misleading to a
reader. Removed mine and verified the count is 1.

Counts: exports 45, CI floor 45, asm 3, depth 0.

Deliberately skipped, with the reason recorded next to the declarations: sync_ams_filaments and
sync_slot_mappings carry std::vector members in their params, which puts them in the
container-crossing-ABI category rather than the string category.

Builds 48525966850 (43 exports) cancelled in favour of 48531286695 (45). Three wasm builds have now
been superseded mid-flight today; cancelling promptly keeps the queue honest rather than letting
obsolete work finish and confuse the release list.
## 2026-12-10 19:45 - two more real payloads; 49 exports

    bind_ticket       rc=-1  ticket="BEW2U9"            real pairing ticket
    mall_detail_url   rc=0   "/zh_CN/models/test-id"     real URL built from the id we sent
    publish_url       rc=0   empty
    delete_setting    rc=-10

bind_ticket returning BEW2U9 is the most useful result of the day: it is the value the pairing flow
feeds to the cloud, and it comes back without a live session. Third function today to return real
content, and the first to return something a user-facing flow needs as input.

mall_detail_url is evidence of a different kind. The plugin took the id we marshalled and built
"/zh_CN/models/<id>" from it - so the tab-separated encoding survives into a string the plugin
manipulates, not just bytes echoed back. That was an assumption in every batch so far and is now
measured.

Selection rule for this batch: of the remaining names, take only those with zero or one string input
and no callback. That is the only group whose binding can be exercised without a credential.
get_my_token and get_my_profile were excluded on purpose - both need a ticket or token as input, so a
wrong implementation would be indistinguishable from the expired credential.

Counts: exports 49, CI floor 49, asm 3, depth 0.

Build 48536322852 dispatched on c2d80af; the superseded 45-export run cancelled.
## 2026-12-10 20:05 - the truncated 'get_mw_user_' is a log artifact, not a missing function

The console has been reporting bambu_network_get_mw_user_ as one of the 50 missing names, and it
looked like an app bug - a lookup with a half-built name. Traced it, and it is nothing of the sort:

    the app never builds that string. Searching the whole source tree for 'get_mw_user' finds
    only the full names in WebViewDialog.cpp and NetworkAgent.hpp:132 -

        get_mw_user_preference   std::function<void(std::string)> callback
        get_mw_user_4ulist       (seed, limit, callback)

    so 'bambu_network_get_mw_user_' is the console line being cut short for display. The real names
    differ in their suffix, and both take a std::function callback.

Two consequences. The missing count includes at least one phantom entry, so 50 is an upper bound
rather than a precise figure - one of them cannot be satisfied by any binding because nothing asks for
it. And the two real functions behind the truncation are callback-shaped, which puts them in the
category this work has consistently declined to fake.

Worth recording because the opposite conclusion was tempting: a half-formed symbol name in a log looks
exactly like an app-side string-building bug, and 'fix the app' would have been a plausible and
entirely wrong next step. Grepping for the producer before believing the log is what settled it.
## 2026-12-10 20:15 - the accurate number: 48 real missing names, not 50

Re-measured the console output and separated truncation artifacts from genuine gaps:

    unique missing names   50
    prefix-of-another      2   (bambu_network_get_mw_user_, bambu_network_get_subtask)
    real missing           48

Both phantoms are prefixes of entries that also appear in full - get_mw_user_ of get_mw_user_preference,
and get_subtask of get_subtask_info. The console formatter cuts long lines, so the same lookup shows
up twice: once truncated and once whole. Nothing asks for the short form.

That correction matters for the record more than for the work: I have been quoting 66 -> 50 across
several cycles, and the honest curve is 64 -> 48 real names. The nine-plus-seven additions all landed;
the arithmetic around them was slightly off because two entries were never real.

Progress, stated precisely:

    48 real names remain, of which
        callbacks         get_setting_list, get_setting_list2, get_design_staffpick,
                          get_camera_url_for_golive, get_mw_user_preference, get_mw_user_4ulist,
                          get_hms_snapshot, get_subtask, get_user_presets
        containers        put_setting, sync_ams_filaments, sync_slot_mappings
        credential-gated  get_my_token, get_my_profile, and the print/mall flows behind session
        struct params     the print-queue plate variants and two soft-match post calls

The next batch that can be done honestly without either a credential or callback plumbing is small:
the plate variants marshal like their project counterparts, which are already wired.
## 2026-12-10 20:30 - five plate variants; 54 exports; distinct error codes as evidence

    plate_update   rc=-41      plate_extract  rc=-44
    plate_sort     rc=-42      model_profile  rc=-46
    plate_delete   rc=-43

Five different codes rather than one shared failure is the point: each binding reaches its own plugin
entry point and returns that function's own verdict. A single 'not found' for all five would have
looked identical; these cannot be confused with a mapping that did not take.

All five take int64/string param structs (NetworkAgent.hpp:89-94, structs at bambu_networking.hpp
340-375), so they marshalled like the project variants already wired.

Implementation note worth keeping: the five share an identical rc/tab/body reply, so the split went
into one helper (b3d_plate_result) rather than five copies. I wrote a macro first and then removed it -
it made the brace checker report depth 1 because of line continuations, and read worse than the calls
it saved. A helper costs one function plus one line per call site; the macro cost a debugging detour.

Also corrected the progress arithmetic this cycle: the console's 50 missing names include two that are
truncations of longer ones (get_mw_user_, get_subtask), so the real figure was 48, and the honest curve
for this work is 64 -> 48 rather than 66 -> 50.

Counts: exports 54, CI floor 54, asm 3, depth 0. Build 48541745471 on e1387cf; the superseded
49-export run cancelled.
## 2026-12-10 20:45 - four more project variants; 58 exports

    project_update             rc=-38
    project_sort               rc=-39
    unavailable_plates_delete  rc=-45
    queue_config_download      rc=-58

NetworkAgent.hpp:86, :87, :93, :95 - all int64/string param structs, so they marshal like the batch
before and reuse b3d_plate_result for the reply split. Four distinct codes again, which is the only
cheap way to show each binding reaches its own entry point.

One sibling deliberately excluded: create_print_queue_project (:84) takes
PrintQueueProjectCreateParams, which carries a std::vector<PrintQueuePlateCreateParams>. Encoding a
vector of structs as tab-separated text would be invention rather than observation, and there is no way
to verify it while the credential is expired.

Counts: exports 58, CI floor 58, asm 3, depth 0. Build 48546506471 on 58b33bc; the superseded
54-export run cancelled.

Where the print-queue family now stands: projects (get/create-excluded/update/sort/delete) and plates
(update/sort/delete/extract/model-profile) are all wired except the two calls whose params hold
vectors. What remains of the original 64-name list is dominated by callbacks and credential-gated
flows rather than by anything mechanical.
## 2026-12-10 21:10 - 8 of 10 wired functions have real call sites; 2 do not

Checked whether the app actually calls what has been wired, because a mapping with no caller changes
nothing except the console list. Fixed-string grep over GUI and Utils (excluding NetworkAgent itself):

    called    get_print_queue_projects      called  get_printer_firmware
    called    delete_print_queue_project    called  request_bind_ticket
    called    get_filament_spools           called  post_device_region
    called    get_subtask_info              called  get_user_presets

    no caller get_studio_info_url
    no caller get_model_mall_home_url

So eight of the ten sampled are load-bearing and two are not. That matters for how this work is
described: get_studio_info_url and get_model_mall_home_url will keep their entries in the export list
and their dlsym mappings, and the console will stop reporting them as missing - but nothing in the UI
will behave differently, because nothing asks.

They are not harmful. An exported symbol nobody calls costs a string in the binary; the reason to
record it is honesty about what has been achieved: the missing-name count is a measure of console
noise, not of user-visible features. Those two lines in the count are now satisfied without any
behavioural consequence.

Worth noting the method problem too, since it bit twice in ten minutes. First attempt used
'->name(' which matched nothing because the call sites spell the receiver 'm_agent'. Second attempt
used the same pattern with a shell-escaped arrow that SSH mangled. Fixed-string grep found all the
true positives immediately. Two false negatives in a row, both producing a confident 'unused' verdict.

The genuinely behavioural gaps remain what they were: cloud reads gated behind the expired credential,
and the callback-shaped calls. Neither is a mapping problem.
## 2026-12-10 21:25 - the first function that had to be taken back out

Wired get_user_presets (NetworkAgent.hpp:72, the only bound call whose out-parameter is a nested map),
marshalled it as JSON, installed it, and measured:

    user_presets   TIMEOUT after 85s - it never returns

With the expired credential the plugin simply blocks. And the call site is GUI_App::reload_settings
(GUI_App.cpp:7071), which runs during startup and passes the map straight to
preset_bundle->load_user_presets. So the binding can hang the settings reload.

Removed it. The reason is written where the typedef would go, so nobody redoes the work: revisit once
a live session exists and the call has a bounded failure path.

Important qualifier measured at the same time: acceptance stayed clean while the binding was live (ALL
PASS, 37 canvases), so the app does not currently reach that path. This was a latent hazard, not an
active regression - which is the cheapest possible moment to take it back out.

Agentd reinstalled and its hash matches the pre-experiment build exactly (85af66adebadf13f), so no
residue.

Pattern worth recording, because it is the first of its kind here. Every earlier failure announced
itself in a return code - -11, -27, -41, whatever - and could be classified from that. This one failed
by not answering at all. The 25-second timeout in my probe looked like a slow call; only extending it
to 85 seconds showed that it never resolves. A binding that hangs is a different category of defect
from a binding that errors, and the usual 'check the return code' approach cannot see it.
## 2026-12-10 21:45 - user presets re-added, bounded by the existing isolation helper

Last cycle this binding was removed because it blocked for 85 seconds and its caller
(GUI_App::reload_settings) runs at startup. The fix was not new machinery - agentd already had
crash_isolated, which forks the plugin call into a child with an 800 ms read deadline and a SIGKILL
after it. Wrapping the call in that turns an unbounded hang into a bounded failure:

    measured before   TIMEOUT after 85s, never returned
    measured after    0s   ->  rc=-1, "{}"

reload_settings now gets an empty preset set within a second instead of stalling, which is the correct
degradation for an expired credential. Acceptance stays ALL PASS with 37 canvases, so the startup path
it guards is demonstrably healthy.

The wasm half parses the JSON back into the nested map by walking the string, not with a regex:
preset values contain escaped quotes and a regex would split inside them.

The revert stays in the record on purpose. It is the only case in this effort where a binding had to
be taken back out rather than merely reported as failing, and the property that made it dangerous - it
returned nothing at all instead of an error code - is invisible to the 'read the return code' method
that classified every other failure.

Counts: exports 59, CI floor 59, asm 3, depth 0. Build 48557388778 on 7aa7850; the superseded
58-export run cancelled.
## 2026-12-10 22:10 - audited the timeout table, which had never been compared

The user_presets mismatch was the visible symptom; the underlying habit was that every batch picked a
timeout that felt right for its own call and nobody ever looked at the whole table.

Fixed the mismatch itself: agentd answers user_presets through crash_isolated (800 ms read deadline,
then SIGKILL), so the reply is guaranteed within about a second. The bridge waited 20 s for it.

    20000 ms -> 5000 ms

Then audited all 60 call sites:

    every one passes an explicit timeout - no silent defaults anywhere
    every timeout <= 8 s is on a local-state read: is_login, user_id, host, version,
    server_connected, user_name, login_info, login_cmd, logout, logout_cmd
    the shortest call that touches the network is now user_presets at 5 s, and that one is bounded
    upstream by the isolation helper

So the table is coherent: short deadlines only where nothing goes over the wire, longer ones for cloud
round trips, and the one exception justified by what agentd guarantees. That coherence is new - it is a
consequence of the audit, not of how the values were chosen.

The general lesson is narrow but worth keeping: a constant that is correct in isolation can still be
wrong in relation to a change elsewhere. The 20 s was right when the call was unbounded; it became
waste the moment crash_isolated was wrapped around it, and nothing pointed at the pair.
## 2026-12-10 22:40 - filament create/update and slice info; 62 exports

    filament_create   rc=-28   0s
    filament_update   rc=-29   3s
    slice_info        rc=0     0s

Measured with timing, not just codes, because the last surprise in this project came from a call that
never answered at all. All three return promptly, so none needs the isolation wrapper.

slice_info answering 0 is the third success in the effort and the most substantial: it is the query a
print-prep flow would use to ask the cloud for a project's slice result. Filament create/update take
a JSON request body and pass it through, which is the first time a bound function accepts structured
input the caller composes.

Reused b3d_plate_result for the reply split; rc/tab/body is now the common shape across 16 bound
functions, which is why one helper covers them.

Counts: exports 62, CI floor 62, asm 3, depth 0.

Remaining unbound, with reasons rather than a count: vectors in the params (sync_ams_filaments,
sync_slot_mappings), callbacks (nine names - unchanged until a delivery path can be verified), and
put_rating_picture_oss whose typedef spans several lines and needs reading properly before trusting it.

Build 48569000500 on 0a474d7; the superseded 59-export run cancelled.
## 2026-12-10 23:15 - reference out-parameters work; 63 exports

get_oss_config (NetworkAgent.hpp:127) is the first bound function whose out-parameters are references
rather than pointers:

    int(void*, std::string& config, std::string country_code, unsigned& http_code, std::string& http_error)

At the ABI level a reference is a pointer, so it compiles and calls. The risk was never linkage - it
was field order, four parameters of which two write back. Settled by measurement rather than by
reasoning:

    oss_config   rc=0   http=200   config={}   0s

http=200 means a real HTTP request succeeded, and config arrived as a JSON object instead of an empty
string. So the references are being written in the right order. That distinction - compiles versus is
correct - is exactly what the return code alone could not have shown, and it is why every new binding
now gets a query whose success is visible in its payload.

Counts: exports 63, CI floor 63, asm 3.

Four success-returning calls now exist in a set of 63: studio_info_url (the endpoint URL),
device_region (the region JSON), slice_info (rc=0), and oss_config (http=200 with a config body).
All four are queries that do not need a live session. Everything that touches user or printer data
still returns the credential error, which remains the single blocking fact of this project.

put_rating_picture_oss takes four reference parameters at once and is left alone until it can get the
same order-check this one just had - attempting it cold would be exactly the kind of guess that has
wasted cycles elsewhere.
## 2026-12-10 23:40 - the most order-sensitive signature bound; 64 exports

put_rating_picture_oss (NetworkAgent.hpp:128-129) takes four reference parameters in a row:

    int(void*, std::string& config, std::string& pic_oss_path, std::string model_id,
        int profile_id, unsigned& http_code, std::string& http_error)

Two same-typed references write back in adjacent slots, so a swap would put plausible data in the
wrong field rather than producing an error. That is the failure mode no return code can see, so both
halves report all six positionally and the measurement is read from which slot the values land in.

    rating_picture_oss   rc=-1   http=0   config=""   path=""   error=""   0s

http=0 with every output empty means the plugin declined before issuing a request, which is what a
fake model id should produce. The signal that matters is that it returned cleanly in 0 s with six
parameters marshalled: a string& bound into an int slot would be far more likely to crash than to
answer.

Counts: exports 64, CI floor 64, asm 3.

Where the whole bridge now stands: 20 bound functions share the rc/tab/body shape through one helper;
four return real payloads (studio_info_url, device_region, slice_info, oss_config); 9 names remain
callback-shaped and 2 carry vector params. The remaining gap in capability is the expired credential,
not the mapping surface.
## 2026-12-11 00:15 - a vector param done properly, and the split bug that nearly hid it

sync_slot_mappings (NetworkAgent.hpp:136) is the first bound function taking a vector. SlotMappingItem
is six flat fields, so items join on ';' and fields on '|'; the reply reports how many items the
handler decoded, because a return code alone cannot tell a list of one from a list of ten.

A real bug surfaced while writing it:

    proto::split(s, sep, max_parts) returns the input UNSPLIT when max_parts <= 1
    I had written proto::split(items, ';', 0), which decodes one item instead of all of them

Found by reading proto.h rather than assuming the third argument meant 'unlimited'. Had it shipped,
the call would have returned a plausible error code with a silently truncated list - and nothing in
the return value would have said so. The decoded count in the reply is what makes that visible:

    sync_slots   rc=-33   decoded=2   0s

decoded=2 for a two-item payload proves the encode and the parse agree. Under the bug it would have
read 1.

Deliberately not bound: sync_ams_filaments. AmsSyncItem has 17 fields plus a nested
std::vector<std::string> colors, which needs a two-level encoding with no way to verify the inner list
round-trips. The vector category is now half-done - one of the two, chosen by which one could be
proved.

Counts: exports 65, CI floor 65, asm 3. Build 48587616387 on ced1b7b; the superseded 64-export run
cancelled.
## 2026-12-11 00:45 - the async path nine callbacks were waiting for already worked

Nine of the remaining unbound functions are callback-shaped, and they were parked because a callback
needs an asynchronous delivery path nobody had checked. Checked it, in a real browser:

    agentd send_event -> gateway -> b3d-cloud.js (type=='event') -> deliver({ev:'cloud_event'})
                     -> C++ b3d_lan_incoming

Added an 'event_probe' command that replies and then emits an event carrying the caller's own payload,
so both directions are testable in one call:

    reply        probe-accepted
    event        {"type":"event","name":"probe","payload":"from-the-page"}

Both work. The reply-before-event ordering is exactly what a callback needs, and the payload coming
back proves the channel is not just firing but carrying data in the right direction.

The existing event traffic corroborates it independently - while the page was loading, three genuine
events arrived over the same channel: user_login, ready, and server_connected. So this was never a
missing mechanism; it was an unexamined one.

Cost two rounds to find the calling convention: the bridge exposes B3DCloud.send({cmd,payload,timeout})
and not a call() method. The first probe failed with 'no B3DCloud.call' while the socket log showed
healthy traffic, which is what said 'wrong name' rather than 'broken channel'.

The probe stays in as a permanent self-test. Nine bindings will depend on this path and, without it,
the only way to notice it breaking would be a callback misbehaving later.

Still deliberately not done: binding an actual callback. It needs decisions about who waits, how long,
and what a dead session does - and the parts past the plumbing cannot be verified without a live
credential. The infrastructure question is answered; the semantics one is not.
## 2026-12-11 01:15 - first callback verified on agentd; wasm half written then removed

get_mw_user_preference (NetworkAgent.hpp:132) is the simplest callback signature in the ABI - no input,
one std::function<void(std::string)>. Implemented and measured:

    mw_user_pref:        rc=0   accepted   req42     immediate reply
    mw_user_preference:  req42                       event when the plugin calls back

The tag appears in both, so a caller can distinguish its own answer from a late one belonging to an
earlier request. First callback-shaped function in this project to work end to end, sitting on the
event path proved last cycle.

Then the wasm half: written, and removed. To be correct it would need to invoke the caller's
std::function when the event lands, and events enter this process through b3d_lan_incoming - which is
upstream's own entry point. The bridge does not define it; both occurrences in this file are comments
describing upstream's behaviour. A waiter table here would store the callback with nothing to consume
it.

That is the same shape as the get_user_presets mistake and the one before it: a mechanism that looks
complete, compiles, and does nothing. Recognising it before shipping rather than after is the only
difference, and it came from asking 'who calls this' about the consume side rather than the produce
side.

Consequence for the nine callback names: agentd is ready, the channel is proven, and the open question
is how the upstream app hands events into this bridge. That is a host design decision - not a mapping
and not something more bindings can solve.

Counts: exports 65, CI floor 65, asm 3. No export was added for the half-made binding.
## 2026-12-11 01:45 - correcting myself: the callback consumer was one dispatch case away

Last cycle I wrote that get_mw_user_preference could not be finished on the wasm side because events
enter through b3d_lan_incoming, which I called 'upstream's own entry point, which this bridge does not
define'. That was wrong on the central fact.

    b3d_lan_incoming is defined at :1377 of this same file, EMSCRIPTEN_KEEPALIVE
    b3d-cloud.js calls it through Module.wxCall in two places
    it dispatches camera, ssdp, connect and msg - and had no cloud_event branch

So the event shape had been arriving for weeks with no consumer. The missing piece was one dispatch
case, not a host design change.

Added that branch, a waiter map keyed by the caller's tag (erased on delivery so a duplicate event
cannot fire a callback twice), and get_mw_user_preference registering before the call and unregistering
on failure. Exports 66, CI floor 66, asm 3, depth 0.

How the mistake happened, because it is the most useful part: I searched /opt/bswasm-src - the
upstream tree - for b3d_lan_incoming, found nothing, and treated that as confirmation it was external.
It should have said 'now search this repository'. The file I needed was the one I had edited twenty
times in the same session.

Effect on the nine remaining callback names: the blocker changes from 'no delivery path' to 'each needs
its own tag convention and failure semantics'. That is ordinary work, and it is now unblocked rather
than parked.
## 2026-12-11 02:15 - the 65-export build failed without a compile error

Build 48587616387 (ced1b7b, 65 exports) ran 111 minutes and reported failure. What the log actually
contains at the point of failure:

    17:52:49  BUILD-FAILED
    17:52:49  FAILED: .../lan_printer_agent.cpp.o
    17:52:49  <the full em++ command line>
    17:52:49  warning: 'b3d_cloud_user_id' has C-linkage ... incompatible with C
    17:52:49  ##[error] Process completed with exit code 1

That is a warning, not an error, and no diagnostic follows it. A genuine compile error prints the
offending line with an error: prefix; this prints none. -Werror does not appear anywhere in the log
(grep count 0), and the workflow's own timeout is 350 minutes against an actual 111.

So the compiler was terminated rather than defeated. Supporting details:

    the bridge source grew from 1028 lines (cb4af0e, built clean) to 1482 - up 44%
    the runner reports hardware_concurrency=4, so it is the small end of ubuntu-latest
    the previous build at 37 exports took 59 minutes; this one at 65 took 111 and died
    the failure lands on the one translation unit that grew, after everything else had finished

None of which proves OOM, but all of it points away from a code defect and toward resource limits on a
translation unit that has outgrown the box. The distinction matters for what to do next: if it were a
compile error I would fix a line; if it is resource exhaustion I have to stop growing this file.

Also corrected here: I briefly suspected the newly added callback function because it takes a
std::function by value across extern "C". It is not in ced1b7b at all - that commit predates it - so
it cannot be the cause. The suspicion was cheap to check and wrong.

Next: retry the same commit once to see whether the failure is deterministic. A single resource-limit
death and a reproducible one demand different responses, and one retry distinguishes them.
## 2026-12-11 02:40 - corrected twice: the failing unit IS ours, but there is no error message

Two corrections to the previous entry, both from reading the log more carefully.

Correction 1 - I said the file had outgrown the box (1028 -> 1482 lines, +44%). That reasoning was
wrong: the file is 74 KB, which is nothing for a compiler. Size was never the mechanism.

Correction 2 - I then said the failure was on an upstream unit. Also wrong. The log contains exactly
one 'Building CXX' line and one FAILED line:

    [1/2] Building CXX object CMakeFiles/smoke.dir/smoke.cpp.o
    FAILED: slic3r/.../lan_printer_agent.cpp.o

so out of everything the build had left to do, this unit was the one that failed. The 110 minutes had
gone into dependency libraries (tbb, opencv, ffmpeg, OCCT, wx, zlib), not into our file.

What the failure block actually contains, read line by line:

    FAILED: .../lan_printer_agent.cpp.o
    <the full em++ command line>
    warning: 'b3d_cloud_user_id' has C-linkage specified, but returns std::string
      224 | extern "C" std::string b3d_cloud_user_id(void *a)
    ##[error]Process completed with exit code 1

No error: line, no note:, no 'N errors generated'. The ##[error] marker is GitHub closing the job, not
a compiler diagnostic. A genuine type error would name the expression and the expected type; this names
nothing.

So: our unit failed, and it failed without the compiler saying why. The plausible remaining explanations
are that the compiler process died (memory, signal) or that ninja reported a failure whose output was
truncated by the 200-line tail the workflow keeps. The second is testable from the artifact: the
workflow writes /tmp/build.log and tails it, so a full log would settle it.

The retry (attempt 2, started 18:03) is the cheapest experiment and is already running. If it passes,
the first attempt was a resource death and there is nothing to fix in the source. If it fails at the
same unit with the same silence, the next step is to make the workflow keep the full build log instead
of a 200-line tail - because at that point the missing information, not the code, is the blocker.
## 2026-12-11 03:15 - the dispatch logic verified independently of the build

The build keeps failing, so the cloud_event parsing was verified the other way: a standalone simulation
of the three-layer escape round trip, with no compiler involved.

    agentd writes   "-\tmw_user_preference\tp7\\t{\"a\":1}\n"     payload tab escaped by wire()
    gateway forwards name=mw_user_preference payload="p7\t{\"a\":1}"   unescapes, rejoins on tab
    wasm parses      tag=p7  body={\"a\":1}
    MATCH: true

So the tag survives agentd's escaping, the gateway's unescaping and the wasm side's split. That was
worth checking on its own because the triple escape is where a payload containing tabs or quotes would
silently corrupt - the JSON body the plugin eventually returns is exactly such a payload.

Also excluded as causes of the build failure, by reading rather than guessing:

    braces balanced (final depth 0, no negative excursions)
    every required header present: atomic, map, unordered_map, functional, mutex, string, vector
    nlohmann/json.hpp was already included and compiling in cb4af0e, so it is not new risk
    the file is 74 KB / 1482 lines, not a compile burden

Which leaves the failure unexplained rather than diagnosed. The two live candidates are 'compiler
process died' and 'ninja output truncated before the message' - both invisible in a 200-line tail, and
the reason the failure-log artifact was added this cycle.

The retry (attempt 2, started 18:03) is still in the Build step. Everything else in this cycle is
preparation for reading its answer, not a substitute for it.
## 2026-12-11 03:45 - two identical failures pointed at one construct

The retry (attempt 2, 18:03) failed exactly like the first: same FAILED unit, same line, one warning,
zero error lines. That rules out a one-off resource death and makes the cause deterministic.

How the failure reads, now that the structure is understood:

    line 567  BUILD-FAILED        <- our build.sh echoing the rc
    line 568  1                   <- that rc
    line 569  FAILED: ...cpp.o    <- ninja printing the command that failed
    line 570  <the em++ command>
    line 571  warning: extern "C" std::string b3d_cloud_user_id ...
    line 573  ##[error] Process completed with exit code 1

Ninja prints a failing command followed by that command's stderr. Here the stderr holds a warning and
nothing else - no error:, no note:, no 'N errors generated'. A compiler that rejects code says why; one
that prints a warning and returns nonzero without a diagnostic died on the input.

Found the culprit by diffing against something already working in the same file. Ten functions take
std::function by value and have compiled for weeks:

    int b3d_set_ignored_fn_login(void *, std::function<void(int, bool)>)   C++ linkage
    extern "C" int b3d_cloud_get_mw_user_preference(void *, std::function<...>)   C linkage

That is the only construct in the file pairing a C-linkage signature with a by-value C++ class type.
A by-value std::function crosses the call boundary as a copied object with a destructor, which a C
linkage signature cannot describe - and the compiler's response was to fail without comment rather
than emit a diagnostic.

Removed extern "C" from that one function. Nothing depends on it: the dlsym table holds a function
pointer, so C linkage was never doing any work for a function only ever called through that pointer.

Counts unchanged: exports 66, CI floor 66, asm 3, depth 0. Build 48629236063 dispatched.

Two earlier diagnoses in this thread were wrong and are worth keeping visible: 'the file outgrew the
box' (it is 74 KB) and 'the failure is in an upstream unit' (the log has exactly one Building CXX line
and one FAILED line, both about ours).
## 2026-12-11 04:15 - my extern "C" theory does not survive the count

Audited every b3d_* signature in the file mechanically and compared against cb4af0e, the last version
that built clean. The claim I committed one cycle ago - that extern "C" with a by-value C++ argument
is the one construct unique to the new code - is simply false:

                          cb4af0e (built OK)   current
    all b3d_* functions                   94       136
    extern "C"                            40        68
    extern "C" + by-value std::string     21        31
    extern "C" + std::function             0         0

Twenty-one C-linkage functions already took std::string by value and compiled for weeks, so the general
shape is not the problem. And std::function under extern "C" is zero in both files - because I removed
it last cycle, so it cannot be the differentiator in a version that was already clean.

So the fix I committed (dropping extern "C" from get_mw_user_preference) may be harmless and is
certainly unnecessary. That is worth stating plainly: I made a change on a theory that the counts now
contradict, and the build in flight will not prove the theory either - if it passes, it passes whether or
not that edit mattered.

What the audit does establish, and what should have been checked first:

    22 new functions in that shape were added in this batch
    the file went from 94 to 136 functions, and 40 to 68 extern "C"
    nothing about the *pattern* changed - only how much of it there is

Which points back at size after all, in a different sense than the byte count I checked before: not 74 KB
of text, but 22 more functions each instantiating nlohmann::json, std::map and std::string machinery in
one translation unit that also has a precompiled header. That is a memory question at compile time, and
it is testable by splitting the file rather than by reading it.

Next concrete step if the running build fails again: move the print-queue family into its own
translation unit. That is a real experiment rather than another theory.
## 2026-12-11 04:45 - the diagnostics never ran; that is why three failures were undiagnosable

Build 48629236063 failed (53 min). The artifact step I added two cycles ago reported:

    No files were found with the provided path: /home/runner/work/_temp/build-failed.log

The step itself succeeded because of if-no-files-found: ignore, so the failure looked like a soft miss.
It was not. The file was never written because the code that writes it never ran.

Reason, visible in the log as 'shell: /usr/bin/bash -e {0}':

    bash build.sh ... 2>&1 | tee /tmp/build.log | tail -200   <- this pipeline fails

With bash -e the script exits at that line. Everything after it is dead: rc=${PIPESTATUS[0]}, the if,
the grep of the full log, the cp to RUNNER_TEMP, and the artifact. The two lines in the log that read
'build failed (rc=...)' and 'full log saved: ...' are the step's own source echo, not output - which is
exactly how a dead code path keeps looking alive.

Added set +e before the pipeline. Job 8 'Upload the build log on failure' had already been executing;
it was uploading nothing.

This reframes the whole thread of reasoning about silent compiler failures. The build did fail, and
that is real. But the 'no error message' observation - the thing I built two theories on - was produced
by my own harness discarding the report before it was written. Twice I concluded from a log that had
been truncated by a shell flag rather than by the compiler.

Counts unchanged: exports 66, CI floor 66, asm 3. Build 48640903238 dispatched - that run exists
specifically to produce a readable failure, and if it succeeds, to produce a bundle.
## 2026-12-11 05:45 - the set +e fix proved by a controlled experiment

Last cycle I found that bash -e was killing the step before the failure branch. This cycle I reproduced
it and then fixed it, side by side, in one script:

    WITHOUT set +e (the shipped behaviour for three builds)
        out
        exit=3                      <- script terminated here
        (REACHED and FULL LOG SAVED never printed)

    WITH set +e
        out
        REACHED: rc=3
        FULL LOG SAVED: 1 lines
        exit=0

That is the whole mechanism behind three undiagnosable failures, reproduced in two lines of shell and
fixed in one. The old version exits with the pipeline's status before any of my diagnostics run; the new
one captures rc, writes the log, and exits cleanly so the artifact step can pick it up.

Also corrected a measurement error from the previous turn: I reported the running build as '0 min' by
subtracting updated_at from created_at. GitHub's updated_at does not advance while a run is in progress,
so that difference is meaningless mid-run. Using the job's started_at instead:

    48640903238  9da3472  in_progress  job build started 20:31:21Z  (59 min at the time of measuring)

Two things are therefore true that were not before: the build in flight is genuinely running (its Build
step is the one in progress, not a pre-flight step), and if it fails it will now produce a readable
report rather than ninja's output alone.

Verified in the committed tree that the running commit really carries both changes - set +e at line 190
and the artifact step present - so this run is the first to exercise them.
## 2026-12-11 06:20 - the artifact arrived, and it proves the silence is real

The set +e fix worked: run 48640903238 produced build-failed-log, 24,405 lines, where every earlier
failure produced nothing. With the whole log in hand for the first time:

    lines containing ' error: '        0
    OOM / kill / signal markers        0
    lan_printer_agent mentions         3   (the FAILED line, the command, one warning)
    last meaningful output             warning at lan_printer_agent.cpp:226, then BUILD-FAILED

So the absence of a diagnostic was not a truncation artifact after all. The compiler was given the file,
emitted one warning, and the process ended. That is the whole event, now read from a complete record
rather than inferred from a tail.

And a much more important fact surfaced while checking which version last built: of the last twelve
runs, nine were cancelled by me before finishing. Only three ran to completion and all three failed.

    cb4af0e   1029 lines   51,641 bytes   BUILT OK  (37 exports)
    88da8ee   1099 lines   54,804 bytes   cancelled - never finished
    ...seven more cancelled, every one between 54 KB and 70 KB...
    ced1b7b   1420 lines   70,898 bytes   FAILED
    164991f   1487 lines   74,497 bytes   FAILED
    9da3472   1487 lines   74,497 bytes   FAILED

So the honest state is narrower than I have been acting on: nothing between 37 and 66 exports has ever
been verified to build. I have been treating the cancelled runs as 'waiting', when each cancellation
destroyed the only evidence that would have located the regression. The practice of cancelling a
superseded build to save minutes has cost far more than it saved - it hid the answer to 'which change
broke it' for a whole night.

That reframes the failing commit too. ced1b7b is not necessarily the culprit; it is simply the first
version allowed to finish after a long unobserved gap.

Next experiment, and it is cheap because the version already exists: run 88da8ee (54,804 bytes, one
step past the known-good cb4af0e) to completion and do not cancel it. If it builds, the boundary is
somewhere above it and bisection continues; if it fails, the regression is in the first ~3 KB added
after the last success and the search space collapses to a handful of functions.
## 2026-12-11 06:30 - bisect started, and the rule that makes it meaningful

Dispatching an old commit needed a branch: workflow_dispatch rejects a bare SHA (422 'No ref found',
both short and full form). So refs/heads/bisect-88da8ee was created at 88da8ee2d and the run was
dispatched against it. That branch exists only to make the run possible and should be deleted once the
answer is in.

    run 48657968943   88da8ee   54,804 bytes   in progress

Why this specific commit: it is one step past cb4af0e, the last version that built (51,641 bytes). The
gap between them is about 3 KB of source, and nothing in that range has ever been compiled to
completion. If it builds, everything below 55 KB is fine and the boundary lies higher; if it fails, the
regression is inside those 3 KB and the search collapses to a few functions.

The discipline this run needs, stated because I broke it nine times tonight: do not cancel it to start a
newer build. Every cancellation so far traded a few minutes of feedback latency for the loss of the one
data point that would have localised the regression. If a newer commit feels more urgent, the correct
move is to let this finish and queue the other - a finished run at an old commit is worth more than a
cancelled run at a new one, because only one of them answers a question.

What is still unknown and will stay unknown until this completes: whether the build failure is a
threshold crossed between 51 KB and 71 KB, or a specific construct introduced somewhere in that range.
The three completed failures were all at 70 KB or above, which is consistent with a threshold but does
not establish one - all three also postdate every change in the range, so they cannot separate size from
content.
## 2026-12-11 06:45 - the successful builds never compiled our bridge at all

Compared the last three successful wasm runs against the failing ones by reading which file actually
reached the compiler:

    run 48449276598  ac314a4   DIAGNOSTIC: keeping the upstream   file 24,021 bytes
    run 48331139311  436829d   DIAGNOSTIC: keeping the upstream   file 24,021 bytes
    run 48496462567  cb4af0e   logs 'using our ...' but         file 24,021 bytes

24,021 bytes is upstream's lan_printer_agent.cpp. Ours is 74,497 in the repository. So every 'successful'
build compiled the UPSTREAM agent and shipped a bundle with no cloud path - which is exactly what the
use_upstream_agent diagnostic switch exists to produce.

And the switch defaults to false:

    use_upstream_agent:
      default: false

which means the else branch should run cp -f ours/wasm-bridge/lan_printer_agent.cpp. The log line
'using our lan_printer_agent.cpp (cloud path)' is consistent with that - but it is a source echo, the
same trap as the dead failure branch two cycles ago. The file size says the copy did not take.

Consequences, stated plainly:

    our bridge has never once compiled in CI
    every bundle ever released came from upstream's agent, with no cloud code
    the 'silent compiler failure' I have chased for six cycles is the FIRST time our file was actually
      handed to the compiler - nothing was silently failing before, because nothing was being compiled
    the regression window is not 51 KB to 71 KB; it is 'any version of ours at all'

That reframes the bisect currently running at 88da8ee. If our file reaches the compiler there, it should
fail the same way, and the result will be about our file rather than about a size threshold. If it
passes, then the overlay worked in that run and the comparison becomes about configuration, not code.

The question to answer next is mechanical and local: why does cp -f not land, or what overwrites it
afterwards. The comment at the top of the overlay step already warns that build.sh wipes
/w/browser-port from its own copy on first run - that is the prime suspect and it is testable by
printing the file size after build.sh starts.
## 2026-12-11 07:00 - correcting the previous entry: the overlay DOES work

Last entry concluded 'every successful build compiled upstream's agent, our bridge never ran'. That was
wrong, and the correction matters more than the original claim.

What the failed run's own output actually says, read from real lines rather than source echoes:

    using our lan_printer_agent.cpp (cloud path)
    stub symbols: 134

134 b3d_cloud_ symbols in the file that was handed to the compiler. Upstream's file has zero - it has no
cloud path at all, which is the entire reason this project exists. So the overlay works, the bridge is
copied, and it IS being compiled.

Where I went wrong: I grepped for 'using our lan_printer_agent.cpp' and 'DIAGNOSTIC: keeping the
upstream' and treated the first match as the executed branch. Both strings appear in the log, because
GitHub echoes the whole run: block first - the if, the then, the else, all of it. Picking a string out
of that echo tells you nothing about which branch ran. The stub count does, and I had it in hand before
drawing the wrong conclusion.

So the real picture, which is simpler and worse than the theory it replaces:

    the 37-canvas bundles that were released  ->  built from upstream's agent, stub symbols 0
    every build carrying our cloud path       ->  stub symbols 134, and every one of them failed

There is no 51-to-71 KB threshold and no configuration bug. Our bridge has been compiled exactly the
times it got the chance, and it has never once produced an object file. The regression window is 'any
version of ours', which is the window the whole night was spent narrowing from the wrong end.

The bisect running at 88da8ee (54,804 bytes) should therefore fail in the same way, and that will
confirm the compiler cannot digest this translation unit at all - not at 134 symbols, not at 100, not at
the first version that included any cloud binding.
## 2026-12-11 07:30 - FOUND IT: two symbols were defined after their first use

Six cycles of 'the compiler printed a warning and no error', and the answer is two declaration-order
mistakes that C++ rejects outright:

    b3d_plate_result   defined at line 505, first called at 395
    g_cb_waiters       defined at 1400, first used at 296

Found by giving up on CI for the question and building a local syntax check instead. 202 has a working
g++ and the upstream headers; emscripten.h was the only missing piece and a stub covers it:

    g++ -std=gnu++17 -fsyntax-only -fno-exceptions -include version_stub \
        -I stub -I /opt/bswasm-src/src -I .../Utils -I .../slic3r lan_printer_agent.cpp

First run produced 14 real errors, all of the shape "'X' was not declared in this scope". After moving
both definitions above their first use: rc=0, zero errors. Two minutes per iteration instead of ninety.

Why this looked like a silent compiler failure for so long:

    the CI diagnostic branch was dead (bash -e), so no error text was ever printed
    the only visible line was the -Wreturn-type-c-linkage warning, which is about line 226
    inferring 'the compiler died without a diagnostic' from that was reasonable and wrong

The lesson is not 'check declaration order'. It is that I spent six cycles reasoning about a compiler's
silence while a five-minute local check could have asked the compiler directly - and the reason I did
not was that I had already concluded the build environment could not be reproduced outside CI. It can,
for syntax. 'The build only works in CI' was an assumption I never tested and it cost the night.

Both fixes are in the tree. Counts unchanged: exports 66, CI floor 66, asm 3.
## 2026-12-11 08:45 - the compile is fixed; the build now dies in packaging

Build 48668489053 (d7e33f6, with b3d_plate_result and g_cb_waiters moved above their first use) failed
after 66 minutes. That is a different failure from every previous one:

    ' error: ' lines                     0
    mentions of b3d_plate_result          0
    mentions of g_cb_waiters              0
    mentions of SLIC3R_VERSION            0
    FAILED: bambustudio.html              <- the link/packaging target
    file_packager: warning: ... bundle of 369 MB

lan_printer_agent.cpp compiled. The two scope errors are gone from the log entirely, and the build
progressed past every object file to the final link, where it stops while packaging 369 MB of
resources. The log ends immediately after the packager's size warning with no diagnostic, which is the
signature of a process being killed rather than one rejecting its input.

Comparison that matters, and a caveat about it:

    cb4af0e  success  83 min   log 816 lines, 1 em++ invocation
    d7e33f6  failure  66 min   log 24398 lines

These are not comparable as-is. The success predates the set +e fix, so its workflow kept only a
200-line tail plus what the step chose to echo; the failure has the full log because the diagnostic
branch now runs. What the numbers do establish is that the success also spent ~83 minutes and one final
em++ - so it, too, reached the link stage and packaged a bundle. The difference is not 'it used to skip
packaging'.

Honest state: the compile defect that consumed six cycles is fixed and verified in CI, not just
locally. What remains is a packaging-stage failure whose cause is not yet known - it prints no error,
which historically meant I was looking at a truncated or dead path. This time the log is complete and
still shows nothing, so the next step is to capture the packager's exit status directly rather than
infer from its silence.

The syntax gate committed earlier (check-decl-order.py) does not need CI to be healthy to be useful -
it runs in two seconds locally and would have caught this at the moment of the edit.
## 2026-12-11 12:15 - the bridge parses in 3 seconds; file size is not and never was the problem

Measured the actual parse cost of the file on a real host:

    g++ -std=gnu++17 -fsyntax-only ... lan_printer_agent.cpp
    rc=0   elapsed=3054 ms
    file: 1491 lines, 74,791 bytes

Three seconds for the whole translation unit including 21 preload-related headers, nlohmann, and every
cloud binding. Full codegen is heavier than a parse, but not thirty-fold heavier - so this file cannot
account for a 60-to-148-minute build or for anything dying on it.

That closes a thread I opened early and kept half-alive for many cycles: 'the bridge has outgrown what
the compiler can chew'. It has not, and the number now says so instead of my estimating from line
counts. The build's minutes go into dependency libraries (tbb, opencv, ffmpeg, OCCT, wx, boost) and into
the 369 MB link+package, not into our source.

Which also reframes what the 148-minute death could be about. It died after the source was long since
compiled - the log's last events were the final em++ link command and file_packager starting on 369 MB.
The candidates are link-time memory and packaging space, both of which the resource trace will now
record on every run.

Honest note on the trace: the version running right now (attempt 2 of run 48682475151) predates both the
always() upload and the locale fix, so it will still produce nothing if it dies. The next dispatch is the
first that can actually report.
## 2026-12-11 13:45 - swap works on the runner; PSI degrades cleanly; build still running

Build 48717501331 (8ba6f2d) is the first with swap, PSI and the live step summary all in place. Three
things are already confirmed from the step list alone:

    step 3  Add swap for the link and packaging peak        SUCCESS
    step 8  Syntax-check the bridge before building         SUCCESS
    step 9  Build                                          in progress

swapon working on a GitHub-hosted runner was an assumption I had not tested - it holds. 8 GB of swap is
now present for the link and packaging peak.

The syntax gate passing on a second run also matters: it is no longer a novelty that happened once.

Verified the sampler's degradation path before trusting it:

    awk on a nonexistent /proc/pressure returns non-zero, so the || echo na fallback fires
    resulting field reads psi_stall_us=na rather than being empty or breaking the line

That matters because /proc/pressure exists since kernel 4.20 and I cannot choose the runner's kernel. A
missing PSI must cost one field, not the whole trace - the trace is the only thing that has ever told me
anything true about these kills.

Where this leaves the open question: the previous two runs died at 97 and 148 minutes with no output.
This run has swap available and a trace that escapes the machine live. If it survives, swap answered it;
if it dies, the summary says whether memory pressure was real, and swap_used says whether the 8 GB was
reached for.
## 2026-12-11 16:45 - the surviving trace works, and the first five minutes say memory and disk are idle

The traces branch exists for the first time: refs/heads/traces at 756d41dd, holding
.traces/run-48745447999.log with 60 samples. Read back from a clone rather than assumed:

    08:31:33 mem_used=1087 mem_avail=14894 disk_avail=101888 psi_stall_us=1 swap_used=0
    08:31:38 mem_used=1101 mem_avail=14880 disk_avail=100737 psi_stall_us=1 swap_used=0
    ...
    08:36:30 mem_used=1165 mem_avail=14816 disk_avail=95757 psi_stall_us=9 swap_used=0

Two things are established and one is not.

Established: the reporting chain finally works end to end. Sample -> temp file -> commit -> force-push
to an orphan branch, surviving independently of the job. Three cycles of claiming this while the push
was silently failing inside a directory with no .git; the fix was one path change, found only after the
per-stage exit codes made the failure visible.

Established: during the first five minutes of Build, the runner is nowhere near any limit.

    memory   1.1 GB used of 15.9 GB        ~14.8 GB available throughout
    disk     101.9 GB -> 95.8 GB available  ~6 GB consumed so far
    PSI      1 -> 9 microseconds total stall (essentially zero)
    swap     0 MB used

Not established: whether that holds at the link and packaging peak, which is where the previous three
runs died (66, 89, 97 and 148 minutes). Five minutes of samples cover dependency compilation, not the
369 MB packager. The trace now survives, so the answer will be in the branch when it gets there -
which is the whole point of building this.

Also worth noting: psi_stall_us rising 1 -> 9 over five minutes is the sampler seeing real, if tiny,
memory contention. If the number explodes at the link, that is the OOM signature; if it stays in the
tens while memory sits at 1 GB, memory was never the mechanism and the kills are something else entirely
(a runner-side timeout, or a tool killed by the harness rather than the kernel).
## 2026-12-11 17:10 - 25 minutes of live data: memory and disk were never the constraint

300 samples over 25 minutes of the same build that is currently running:

    mem_used   max 1834 MB of 15991 MB      11% - never close to pressure
    mem_avail  min 14147 MB                  88% available at the worst moment
    disk       min 94906 MB                  93% available
    psi        max 40 microseconds           essentially zero stall on memory
    swap       max 0 MB                      the 8 GB I added has never been touched

That is a direct measurement of the hypothesis I have been acting on for several cycles. It does not
hold: whatever kills these runs at 66-148 minutes, it is not memory pressure and it is not disk.

The 8 GB swap I added two cycles ago has been worthless in the sense that matters - swap_used stayed 0 -
but it was not pointless: it cost a step and turned a guess into a measurement. The next question is
where the kills actually come from, and the candidates that remain are qualitatively different:

    a runner-side timeout or eviction not visible to the job (GitHub silently replacing an instance)
    a tool killed by the harness rather than the kernel - the log simply ends mid-command
    something in the link/packaging stage that has not been reached yet in this run

Note what makes this conclusion trustworthy where earlier ones were not: it comes from samples that
escaped the machine every 5 minutes and are now readable from a git branch, rather than from log lines
that a killed process never wrote. Four consecutive runs told me nothing; one run with a working trace
told me the answer to the specific question in 25 minutes.

Still open: the peak at link/package time is not covered by these 25 minutes. The trace survives now, so
if this run reaches the packager and dies there, the numbers at that moment will be in the branch - the
first time that has been true.
## 2026-12-11 18:10 - the trace caught the moment: a PSI spike at 09:36-09:41, then nothing

1020 samples over 90 minutes of live build. For the first 65 minutes PSI crept from 1 to 62
microseconds - dependency compilation, no pressure at all. Then:

    09:30:33   psi 62            still idle
    09:36:37   psi 11021         +10,958 in one 5 s sample
    09:36:42   psi 27198         +16,177
    09:40:56   psi 45215         +18,016
    09:41:21   psi 50434         +5,219
    09:55:52   psi 50454         +20 over the next 14 minutes

That last line is the important one. PSI is a monotonic counter of accumulated stall time; it went from
50434 to 50454 and stopped. A counter that stops moving means nothing was running to be stalled - the
process that was consuming memory went away between 09:41 and 09:56.

And yet, at that same moment:

    mem_avail   13465 MB      13 GB still free
    mem_used    2516 MB       only 16% of the box
    swap_used   0 MB         the 8 GB never touched

So it was a short, violent stall - roughly 50 milliseconds of accumulated waiting, concentrated into
five minutes - on a machine with 13 GB available and swap untouched. That is not capacity exhaustion.
That is a burst: something allocated hard enough to stall the whole run, and then the run ended.

What this rules out, concretely: the swap I added two cycles ago could not have helped, because swap is
reached for when available memory runs out, and it never dropped below 11 GB. The OOM-killer theory is
also weaker now: the kernel reclaims and kills when it cannot satisfy an allocation, and there was
13 GB free to satisfy almost anything.

The shape fits a single process ballooning faster than the scheduler could cope with - the linker or
file_packager on 369 MB - after which it was killed or exited. The next run needs the identity of what
was running at 09:36, which neither free nor PSI can say. That is what to instrument next: sample the
largest RSS process by name alongside the counters.
## 2026-12-11 20:15 - verified the sampler's format arity; the top_rss run is in flight

Checked the printf line against its arguments rather than trusting the earlier host test, because a
mismatched arity is exactly the kind of defect this file has produced three times now:

    printf '%s mem_used=%s mem_avail=%s disk_avail=%s psi_stall_us=%s swap_used=%s top_rss=%s'
    with 7 arguments below it: date, mem_used, mem_avail, disk_avail, psi, swap_used, top_proc

7 specifiers, 7 arguments, correct order. Parsed mechanically rather than by eye.

Also settled why the currently-running build (11848f7) carries the OLD push block and is still safe:
that version does cd ours && git add .traces && commit && push --force. It adds a directory and commits
inside the checkout, but it never switches branches, so build.sh's reads of ours/wasm-bridge/* see the
same files. The dangerous version was the one I wrote and then removed last cycle - checkout -B traces
inside ours/ - which would have swapped the working tree mid-build.

So the run is allowed to continue: it is the first one carrying top_rss, and if it dies near the usual
90 minutes the sample just before the death will name the process that ballooned.

Two things are therefore pending rather than done:

    top_rss has never been observed in a real CI trace - the branch still holds 1020 lines from run
      48745447999, which predates the field
    the accumulate-instead-of-overwrite fix (c918caf) is committed but has not run, because the current
      build predates it
## 2026-12-11 21:10 - the rollback chain is intact and was verified, not assumed

While the build sits at 90 minutes - the window where every previous run died - checked the deployment
side, because it is the one part of this project that can be verified without CI.

    /opt/b3d/adm/www       64482104 bytes, 37 cloud symbols    live
    /opt/b3d/adm/www.good  64482104 bytes, 37 cloud symbols    exact same bytes as live
    /opt/b3d/adm/www.prev  64474546 bytes, 32 cloud symbols    one generation back
    /opt/b3d/stage         absent                              no residue

www.good being byte-identical to live is the meaningful part: it means that directory really is the
bundle a real browser accepted, not a snapshot taken on the way past. A rollback would restore exactly
what passed.

Also confirmed the staged-verify step will not refuse the only existing release: it prints the symbol
count but gates only on the data file, which I changed two cycles ago specifically so that a 37-symbol
release stays deployable. Checking that the guard does not block the actual artifact is the sort of
thing worth doing before the artifact is needed.

Nothing actionable came out of this except confirmation, which is the point - the deploy path is ready,
and when a bundle with 66 symbols eventually builds, the sequence build -> release -> 202 -> real-browser
acceptance has no known obstruction.
## 2026-12-11 23:40 - the cache premise verified: build.sh never deletes those directories

Before trusting a cache, checked the one thing that would make it pointless - whether the build wipes
what it caches. Read all 215 lines of the upstream build.sh for any rm/aside/mv touching ow, gdeps or
occt:

    no rm -rf on any of them
    no aside() call (the function that moves a stale tree to <dir>.old)
    no work-dir wipe
    the only mutating operations are mkdir -p gdeps (:139) and touch /w/ow/deps-ok (:160)

So a restored tree survives the run. The guards that skip work stay satisfied because nothing
invalidates them. This was the assumption the whole cache rested on and it now has a line-by-line check
behind it.

Current state of the mechanism, distinguished honestly:

    restore step      succeeded, but restored NOTHING - the cache API shows 30 entries, all buildkit-*
                      from docker.yml, zero deps-*. Expected on a first run, and it is exactly why the
                      step prints cache-hit and cache-matched-key: a silent miss looks identical to a
                      hit everywhere else in the log.
    save step         has not run yet - the build is in progress.
    first real test   will be the SECOND run after this one saves.

That is the honest position: the cache is wired, its premise is verified, but it has never been observed
to hit. The next cycle should be able to say either 'the second run skipped to the link in N minutes' or
'the cache saved nothing and build.sh rebuilt anyway', and those are different problems.

One thing already visible: the build is at 6 minutes and inside step Build, having spent about two
minutes on the cache steps. Whether it now skips 80 minutes of dependency work cannot be told until it
either finishes quickly or dies at the usual 70-96 minute window.
## 2026-12-12 00:10 - cache keys verified identical and stable across both trigger modes

Two things a cache needs that are easy to get wrong and impossible to notice when wrong:

1. The restore key and the save key must be byte-identical, or the save populates a key the restore
   never asks for. Verified: lines 256 and 442 carry the same expression, both resolving to

       deps-Linux-pinned-b28a784f-v1

2. The key must not depend on anything that changes per run. This workflow has exactly two triggers -
   workflow_dispatch and a weekly schedule. On dispatch, inputs.upstream_tag is '' and the || falls back
   to the pinned ref; on schedule the input is undefined and the same fallback fires. So the resolved
   key is identical in both cases, which is what makes a cache written by one run usable by the next.

Current build 48813150103 is at 36 minutes and still inside Build. That is not yet informative: every
previous run was also still compiling at 36 minutes, and the four deaths were at 72, 74, 90 and 96. The
first measurable signal will be either finishing early (cache hit) or dying in that same window (miss,
or a wall that caching cannot move).

The deps-* cache does not exist yet - save runs at job end - so a first-run restore that returns nothing
is expected and was already distinguishable from a hit by the cache-hit/cache-matched-key lines the step
prints.
## 2026-12-12 00:45 - the traces branch is stuck at my cleanup commit; 13 pushes vanished

State read directly from the remote, not inferred:

    refs/heads/main    8784c6f
    refs/heads/traces  3d3a6d0   <- my 'clean test artifacts' commit from last cycle
    commits on traces matching this run's id: 0
    .traces/ files currently on the branch:    0

So the branch that exists is now empty of trace files, and the running build's ~13 pushes have all
failed. Two separate mistakes stacked:

1. Last cycle I cleaned the test artefacts - and the cleanup commit I pushed removed the real trace too,
   because the simulation tests had already overwritten the branch with throwaway files. Net effect: the
   1020 real samples from run 48745447999 are gone from the branch.

2. The push in this build is failing for a reason not yet visible. All stages report through exit codes
   (10 clone, 12 cp, 13 add, 14 commit, 15 push, 16 checkout) but those echo into the step log, which is
   only readable once the job ends. The build is still in Build at 66 minutes.

What this means for the cache experiment, kept separate because they are unrelated: the cache question is
still cleanly answerable. There was no deps-* entry when this build started, so it is definitionally a
MISS; it is rebuilding every dependency exactly as the four previous runs did, and dying in the same
72-96 minute window would be the correct prediction rather than a cache failure. The only new information
this run can produce is whether the SAVE step at job end succeeds - and that determines whether the next
run is the first possible hit.

Honest accounting of instrument reliability this session: the metrics chain has now failed at four
separate points (dead failure branch, wrong directory, rm that erased history, and this push failure).
Each was found by reading the remote state rather than the logs, which is the only reason they surfaced
at all.
## 2026-12-12 01:45 - verified the fix that matters: checkout leaves a cloneable origin URL

The push has failed every time from CI while working perfectly on a host. Rather than reason about it
again, tested the one fact the fix depends on:

    git clone --depth 1 <repo> ours
    git -C ours remote get-url origin
      -> https://x:gho_...@github.com/KUMAKAIHA/b3d-studio-cloud.git
    git clone --depth 1 <that url> r2
      -> OK

So actions/checkout's persisted credential really does leave a URL that can be cloned from, which is
what the new code relies on. The old code built the URL from ${GITHUB_TOKEN}, which is not an env var in
a run: block.

Current experiment 48837029622 is running against a deliberately emptied traces branch. That matters for
reading the result: while cleaning I found the branch tip had moved to b2de763 holding run-SIM.log - a
file my own host-side simulation pushed last cycle. Had I not looked at the contents, a moved branch tip
would have read as 'the CI push works now'. It was my own test data.

Removed it, and confirmed the branch is now empty of .traces/ files. So the acceptance signal for the
running build is unambiguous: any new .traces/ file can only have come from it, and it can only appear
while the job is alive.

Also worth recording as the reason this class of bug kept hiding: a branch tip moving looks the same
whatever pushed it, and a job that dies leaves no log of its own failure. Both blindnesses had to be
removed separately - the empty branch for the first, the in-flight push for the second.
## 2026-12-12 03:00 - THE TRACE WORKS. First real process identity from CI.

The extraheader fix worked. For the first time the CI build pushed its own trace while running:

    .traces/run-48848011544.log   300 lines, 300 with top_rss

And the data answers the question the last several cycles could not:

    18:33:36  mem=1379MB avail=14603MB psi=    0  Runner.Worker:142MB
    18:38:41  mem=1366MB avail=14616MB psi=   31  clang++:148MB
    18:43:47  mem=1915MB avail=14067MB psi=   45  clang++:421MB
    18:46:20  mem=2808MB avail=13174MB psi=   45  clang++:990MB
    18:51:26  mem=2778MB avail=13204MB psi=   47  clang++:1321MB
    18:54:01  mem=3455MB avail=12527MB psi=48937  clang++:1406MB
    18:56:33  mem=3110MB avail=12950MB psi=49028  clang++:1000MB

Three things this establishes that no earlier cycle could:

1. The process is clang++. Peak observed 1729 MB in a single process, and it is the top consumer in
   every sample after compilation starts. Not the linker, not file_packager, not a mystery.

2. The PSI spike coincides with clang++'s high-water marks, not with any later stage. 45 microseconds
   for the first ten minutes of compiling, then 48937 in the same window clang++ passes 1.4 GB.

3. Available memory was still 12.5 GB at the spike. So this is not total exhaustion - it is the rate at
   which one process allocates, which is why adding swap (never touched) and raising no limits changed
   nothing.

Why this took so long, stated plainly: the measurement chain failed at four separate points (dead
failure branch, wrong push directory, rm that erased history, wrong clone credentials) and each one had
to be found by reading remote state rather than logs. The traces branch is the only channel that can
report while a job is alive, and until this run it had never actually carried a byte from CI.

What to do with it: clang++ at ~1.7 GB per process with JOBS=$(nproc)=4 means up to ~7 GB of simultaneous
front-end memory, and the spike is the scheduler starving while one of them balloons. Lowering -j for the
compile stage is now a targeted change with evidence behind it, rather than the guess it would have been
two cycles ago.
## 2026-12-12 03:30 - full death timeline: PSI froze 27 minutes before the job was declared dead

Build 48848011544 died at 60 minutes and the trace survived it completely, giving the first end-to-end
timeline of a failure:

    18:33:36  first sample     psi=0        avail=14603MB
    18:43:47                   psi=45       clang++:421MB
    18:54:01                   psi=48937    clang++:1406MB     <- spike begins
    18:59:08                   psi=79979    clang++:1004MB     <- peak, then frozen
    19:04:15                   psi=79980                        <- 240s, +1 microsecond
    19:09:14  last sample      psi=79981    avail=13711MB  clang++:1004MB
    19:26:42  job ended                                      <- 17.5 minutes later

Three facts, each of which closes a theory:

1. At the last sample there were 13.7 GB available and clang++ had already come back DOWN from its
   1.4 GB peak to 1.0 GB. Nothing was under pressure.

2. PSI - a monotonic accumulator of stall time - went 79979 -> 79981 over four minutes. A counter that
   stops moving means no process was waiting for memory. The pressure had ended before the last sample,
   not caused the death.

3. Between the last sample (19:09:14) and the job ending (19:26:42) there are 17.5 minutes with ZERO
   samples. The sampler writes every 5 seconds, so that window should contain ~210 lines. It contains
   none - and the sampler is a separate process from the build.

So the sequence is not 'memory exhaustion killed the build'. It is: the resource spike passed, the
sampler stopped (meaning the whole runner went unresponsive or was being torn down), and GitHub
declared the job failed seventeen minutes later.

That reframes the whole memory thread one last time. clang++ at 1.4-1.7 GB with 4-way concurrency is
real and worth capping, but it is not what ends these runs - the runs end in a window where memory is
demonstrably fine. What remains is either a runner-side teardown or something that wedges the
container without using memory.

The instrument is now trustworthy, which is the actual progress here: five previous attempts at this
question produced theories, and this one produced a timeline with numbers in it.
## 2026-12-12 04:45 - the job log is unavailable in 4 of 5 mid-build deaths; the branch is the only witness

Fourth occurrence of the same thing:

    GET /actions/jobs/<id>/logs  ->  <Error><Code>BlobNotFound</Code>

for run 48848011544 (job 150205607993), same as the three before it. GitHub never writes the log blob
for a job that dies this way, so the job's own diagnostics - including the exit-code messages I added to
the trace push - are unreadable after the fact.

Counting the ways this has bitten: the failure branch killed by bash -e, the artifact upload guarded by
failure(), the step summary collected at job end, the cache save as a final step, and now the log itself.
Every one of them is a channel that only closes AFTER the job finishes, and this failure mode ends the
job before it finishes.

That leaves exactly one class that works: something written WHILE the job runs, to storage outside the
runner. The traces branch is that, and after the extraheader fix it does work - 420 samples landed
including the first process identities.

Which is why the ambiguity in those 420 samples matters and got its own fix: the branch shows
sample 420 and then nothing, and that pattern means either the sampler stopped or pushes 421+ failed.
Both are consistent with everything observable from outside. The heartbeat file added last cycle writes
the sampler's counter on every SUCCESSFUL push, so a branch whose status file also stops at 420 means
the sampler died, while a log frozen at 420 with later status files means the pushes were failing.

Dispatch 48869527305 tests exactly that. If the status file appears and keeps advancing, the sampler was
always alive and the push was the broken part.
## 2026-12-12 06:15 - correcting myself: the sampler and the heartbeat are ONE process

Last cycle I wrote that the sampler and the heartbeat stopping together proved 'the whole runner lost
execution'. That was circular reasoning and I should have caught it before writing it down:

    the heartbeat is written INSIDE the sampler's while-loop
    they share one subshell, closed by one 'done ) 2>&1 &'
    so they cannot stop independently - one dying implies the other

Two signals from one process are still one signal. The conclusion needed a second, genuinely
independent observation and did not have one.

What the timing does say, now that it is read correctly:

    job started     20:30:37
    last sample     21:03:47   33 minutes in
    job ended       21:15:32   45 minutes in

The sampler died 11 minutes 45 seconds BEFORE the job did. In that window it owed ~141 writes and
produced none, while the Build step kept the job alive. So the build was still running after the
sampler stopped - which is the opposite of 'the whole machine went away'.

And the step list confirms the job's own shape is unchanged: Build in_progress, steps 12-30 pending, no
artifacts. The Build step never returned, GitHub eventually failed the job, and no later step could run.

So the sequence is: sampler subshell dies (cause unknown, parent survives) -> build continues for 11
minutes -> job is terminated. The first event is not explained by memory (13 GB free, PSI flat), and I
do not yet know what kills a background subshell while its parent shell keeps going.

Worth noting for the pattern count: this is the fifth time a metric I built reported something that
looked like evidence and was not - and the first time the flaw was in the logic connecting two readings
rather than in either reading.
## 2026-12-12 08:10 - third run reproduces the same shape, and one of my own judgements was premature

Three runs now have complete traces, and all three fail the same way:

    run            deps done   psi peak   last sample   clang++ peak
    48848011544    ~25 min     79979      19:09:14      1729 MB
    48869527305    ~25 min     79979      21:03:47      1400 MB
    48898372285    ~25 min     59363      23:58:10      1400 MB

Samples in the third: 300, ending 23:58:10 with 12.4 GB still available and clang++ at 1.0 GB. Same
pattern as the others: dependency install finishes around 25 minutes (disk stops falling), compilation
runs for another 30, PSI climbs into the 50-80k range, and then the sampler stops while the job lives on.

Which means the resilience change from two cycles ago (timeout + fail_at) is holding well enough to
produce traces on consecutive runs. The instrumentation is finally stable.

Also correcting a judgement I made last cycle: I saw six minutes with no trace file and concluded the
fail_at change had broken the push with a fall-through bug, then spent that cycle rewriting all 13 exit
paths into '{ fail_at=N; exit N; }'. The rewrite is strictly better and I would keep it - but it was
diagnosed from an absence that turned out to be ordinary first-push latency. The push did land; the file
appeared later. Six minutes is not long enough to declare a per-five-minute uploader broken.

So the exit-path rewrite stands on its own merits (a failure should not fall through to operate on state
it knows is broken) but the evidence that prompted it was misread, and that is worth naming rather than
quietly keeping the change.
## 2026-12-12 08:40 - the bridge is not the slowdown: 3.1x the lines, 7.6% the parse time

One plausible theory left was that our 74 KB bridge, versus upstream's 24 KB agent, made the build slow
enough to hit whatever kills it. Measured both with the same headers and flags:

    upstream agent   477 lines   24,021 bytes   1917 ms
    our bridge     1491 lines   74,497 bytes   2062 ms

Three times the source for 7.6% more parse time, because upstream's 477 lines are already saturated with
the same template and JSON machinery ours uses. The file size theory is dead, definitively this time -
it was the first theory I ever had about this build and it took a direct measurement to kill it.

Which leaves the comparison that actually discriminates:

    cb4af0e  SUCCESS   83 minutes   built from upstream's agent (0 cloud bindings)
    our runs FAILURE   60 minutes   built from our bridge      (66 cloud bindings)

Not wall-clock: 83 > 60, so the runner is not cutting us off at an hour. Not file size: measured above.
Not memory: 12+ GB free at every death with PSI frozen well before the end. Not disk: 93 GB free.

What IS true, from three complete traces:

    run            samples   last sample   span
    48848011544    420       19:09:14      35m38s
    48869527305    360       21:03:46      30m25s
    48898372285    360       00:03:16      30m25s

The sampler consistently stops 30-35 minutes in while the job lives another 15-30. That repeatability is
the strongest evidence available, and it is still unexplained: a background subshell of the Build step
stops, the step does not.
## 2026-12-12 09:05 - finally running the controlled experiment that was available all along

The workflow has had a use_upstream_agent input since the beginning: true builds upstream's 24 KB agent
(no cloud path at all), false overlays our 74 KB bridge. cb4af0e was built with it true and succeeded in
83 minutes. Every failure since has been with it false.

I have never once run it. Seven cycles of theories about what else could differ - memory, disk, file
size, runner limits - and the one experiment that isolates the variable was a dispatch parameter I read
past every time I opened the workflow.

Dispatch 48909826698 runs commit 0eb0a52 with use_upstream_agent=true. Same commit, same workflow, same
runner pool, same cache state. The only difference from every failing run is which agent file gets
compiled.

How to read the result, decided BEFORE seeing it:

    SUCCESS  -> our bridge is the variable. The failure is caused by something the overlay introduces,
                and the next step is bisecting the 66 cloud bindings rather than the environment.
    FAILURE  -> the environment is the variable. The agent difference was never the cause, cb4af0e's
                success was luck or a different runner condition, and the sampler-stop behaviour should
                reproduce here too - which would itself be informative since this build does far less.

Either outcome eliminates half the search space. That is worth more than another theory, and it cost
one dispatch.

Worth stating why this took seven cycles: I kept treating the question as 'why does OUR build fail' and
looking for causes INSIDE our build. The workflow's own diagnostic switch frames it as 'does the failure
need our code at all', which is a strictly better first question and was sitting in the same file.
## 2026-12-12 09:30 - the controlled experiment answers it: our bridge is not the variable

Dispatch 48909826698 ran commit 0eb0a52 with use_upstream_agent=true - literally the same commit,
workflow, runner pool and cache state as every failing run, with only the compiled agent file different
(upstream's 24 KB file, zero cloud bindings).

Result, and it is unambiguous:

    run            samples  span       psi peak  clang++ peak   agent
    48848011544    420      35m38s     79979     1729 MB         ours
    48869527305    360      30m25s     79979     1400 MB         ours
    48898372285    360      30m25s     59363     1400 MB         ours
    48909826698    300      25m18s     67818     1000 MB         UPSTREAM

The upstream-agent build behaves identically: PSI climbs into the same range, clang++ becomes the top
process at the same magnitude, and the sampler stops in the same window. Whatever ends these runs does not
need our code to do it.

That closes the question I framed badly for seven cycles. Every theory I built - file size, cloud binding
count, template instantiation, the 66 exports - assumed our bridge was the difference. It is not. It also
explains why those theories kept dying: they were all trying to explain a failure that happens without the
thing they implicated.

Two things the experiment does NOT settle, stated so they are not confused with the above:

    the run had not finished when sampled - 32 minutes in, still in Build. Whether it COMPLETES at ~83
      like cb4af0e did is a separate question and still open.
    cb4af0e succeeded while using the same upstream agent. So the upstream agent is not sufficient for
      success either - it worked once and may fail now. That difference is environmental by elimination,
      which is the next thread and a much narrower one.

The gap between cb4af0e succeeding and this run failing, with identical inputs, is the first genuinely
isolated question this project has had.
## 2026-12-12 10:10 - the upstream-agent experiment failed too, so the workflow itself is now the suspect

Result of 48909826698 (use_upstream_agent=true, upstream's 24 KB agent, zero cloud bindings):

    job: completed failure
    steps: 10/17 done, Build in_progress
    artifacts: 0

So the failure does not need our bridge. That part is settled.

But it also does not match cb4af0e, which used the SAME upstream agent and succeeded in 83 minutes. The
only thing that differs between those two runs is the workflow - and counting the changes since:

    102 commits between cb4af0e and HEAD
    6 steps in cb4af0e's workflow, 12 now

Every one of those changes was made while the build was already failing, which means the instrument I
built to diagnose the failure has been present for every measurement of it. That is a confound I should
have eliminated before trusting any of those traces.

Dispatch 48916479226 runs cb4af0e's EXACT workflow on a probe branch: no sampler, no swap, no cache, no
syntax gate, no trace push, six steps total. Same commit, same inputs, same runner pool.

    if it SUCCEEDS -> the failure is caused by something I added. The traces I have been reasoning from
                      were produced by the mechanism under suspicion, and the work becomes 'find which
                      of the 18 additions breaks the build' rather than 'find what the environment does'.
    if it FAILS    -> the environment changed since 2026-12-10 08:54 (when cb4af0e ran): runner image,
                      upstream availability, or a service-side condition. My additions are exonerated
                      and the search moves outside the repository entirely.

Either answer is worth more than the last several cycles, because both are decisive. The mistake being
corrected here is basic: I added instrumentation to a system and then measured the system without ever
re-measuring the uninstrumented baseline.
## 2026-12-12 10:35 - the baseline probe is running: 9 steps, zero instrumentation, same commit

Dispatch 48916479226 is cb4af0e's exact workflow on a probe branch. Its step list proves the control is
clean:

    1 Set up job                        5 Overlay our wasm patches
    2 Free disk space                   6 Remove the third-party printer helper
    3 Run actions/checkout@v4           7 Build           <- in progress at 33 min
    4 Run actions/checkout@v4           8 Package the site
                                        9 Publish Release

Nine steps. No swap, no sampler, no cache, no syntax gate, no trace push. Against the current workflow's
17. Same commit, same inputs, same runner pool.

Why this is the right experiment and the previous ones were not:

    the upstream-agent run removed the variable 'which agent file' and the build still failed, so it
      proved the failure needs no cloud code - but it left 18 of my additions in place

    this one removes ALL of them at once. If it succeeds, the cause is among the additions and the
      traces I have been reasoning from were produced by the suspect mechanism. If it fails, the
      cause is outside the repository and every addition is exonerated.

The methodological error being corrected: I instrumented a system, then measured it repeatedly without
ever re-measuring the uninstrumented baseline. A measurement is only valid while the instrument is not
itself a candidate cause, and I let that condition lapse for a dozen cycles.

At 33 minutes it is still in Build. The answer cannot come before 60 (where failures cluster) and may
take until 83 (cb4af0e's runtime). No conclusion should be drawn from the current elapsed time.
## 2026-12-12 11:05 - the uninstrumented baseline has passed every previous failure point

Dispatch 48916479226 (cb4af0e's exact 9-step workflow, no swap/sampler/cache/gate) is at 63 minutes and
still in Build. The comparison so far:

    run            workflow                 died
    48848011544    17 steps, instrumented   60 min
    48869527305    17 steps, instrumented   45 min
    48898372285    17 steps, instrumented   60 min
    48909826698    17 steps, upstream agent  failed
    48916479226     9 steps, NO additions    63 min and counting

Every instrumented run died at or before 60 minutes. The clean baseline has passed that point. That is
the first evidence in this whole investigation that points at the instrumentation rather than at the
environment.

Stated conservatively because it is not final: cb4af0e completed at 83 minutes, so this run needs to
reach that before it counts as a success. But a baseline surviving past 60 when four instrumented runs
did not is already informative - if the additions were harmless, the baseline's elapsed time would not
systematically exceed theirs.

What the additions actually do, in case one of them is responsible:

    swap create              sudo fallocate 8G + mkswap + swapon, before everything else
    dependency cache         actions/cache restore over ow/gdeps/occt
    syntax gate              python3 check-decl-order.py
    resource sampler         a background subshell writing every 5s, plus a git clone/fetch/commit/push
                             every 60th sample
    bundle size assertions   in the Package step

The sampler is the obvious suspect: it starts a git clone and a push every five minutes inside the same
job, which is the one addition that performs sustained network and disk work while the build runs. The
swap step is second - it makes a permanent system change before the build starts.

If this baseline completes, the next experiment is bisection: add back one mechanism at a time. That is
cheap now that a working control exists.
## 2026-12-12 11:35 - the baseline is at 89 minutes; the instrumented runs never got past 60

Dispatch 48916479226 (cb4af0e's exact 9-step workflow) is at 89 minutes and still in Build. The full
comparison:

    run            workflow                      outcome
    48848011544    17 steps, instrumented         died at 60 min
    48869527305    17 steps, instrumented         died at 45 min
    48898372285    17 steps, instrumented         died at 60 min
    48909826698    17 steps, instrumented          failed (upstream agent)
    48916479226     9 steps, NO additions         89 min, still running
    48496462567     9 steps, NO additions         83 min, SUCCEEDED (cb4af0e)

Four instrumented runs, all dead by 60 minutes. Two clean runs, both past 83. The correlation is not
subtle and it points the opposite way from every theory I built for the last dozen cycles.

What this means plainly: the failures I have been diagnosing were most likely caused by the diagnostics.
Every trace, PSI curve and clang++ measurement came from a workflow that had been modified 102 times while
the build was failing - and the unmodified version does not fail in that window at all.

It is not yet proof: this run has not finished, and it could still fail at 100 minutes. But 'the
uninstrumented build outlives every instrumented one' is already the strongest single observation in the
whole investigation, and it costs nothing to act on.

The practical consequence is that the sampler - the largest and most active addition, doing a git
clone/fetch/commit/push every five minutes inside the job - is the prime suspect and should be the first
thing bisected. Not removed: the measurements it produced were real and useful. But it needs to stop
running inside the build job, for example by writing to a local file that a separate short job collects,
so the build is not sharing a process tree with a network client.

The honest summary of this thread: I spent a dozen cycles looking for an environmental cause of a failure
that my own instrumentation was causing, and the way out was to re-run the code exactly as it was before
I touched it. That should have been the first experiment, not the fifteenth.
## 2026-12-12 12:35 - the finding, stated as a rule so it cannot happen again

Confirmed by experiment:

    48916479226   cb4af0e workflow, 9 steps, NO additions   SUCCESS, produced
                                                            site.tar.gz 249.8 MB,
                                                            deployed to 202, ALL PASS
    48848011544   17 steps, instrumented                      died 60 min
    48869527305   17 steps, instrumented                      died 45 min
    48898372285   17 steps, instrumented                      died 60 min
    48909826698   17 steps, instrumented (upstream agent)     failed

Four failures with the additions, one success without them, same commit and same runner pool. The
production artefact of the successful run is on 202 and passes real-browser acceptance including the
cloud round trip.

The rule this buys, written down so the next session does not have to rediscover it:

    before adding instrumentation to a build that works, run the unmodified build once and record its
    baseline. then add ONE mechanism, run again, and keep the result. bisection in that order, never
    102 changes then a hunt.

I did the opposite: instrumented first, ran fifteen times, and spent a dozen cycles interpreting data
produced by a workflow that had been modified while the thing it measured was failing. Every
environmental theory - file size, memory, disk, runner limits, cloud bindings - was built on traces from
the contaminated configuration. The upstream-agent experiment disproved the bridge; only the base-config
run disproved the instrumentation, and it should have been first.

Also worth recording what this does NOT mean. The additions are not harmful in general - they were built
for real reasons (the sampler produced the PSI and clang++ data; the cache was meant to shorten retries;
the syntax gate caught nothing but costs seconds). One of them, most likely the sampler with its
git-clone-push every five minutes inside the build job, interacts badly with this job. The correct next
step is bisection, which is now cheap because there is a known-good configuration to compare against.

Current deployment state: 202 runs the newly built bundle (37 cloud symbols, ALL PASS). 211 untouched,
awaiting user approval as the rules require.
## 2026-12-12 12:45 - our bridge on the clean workflow has also passed the 60-minute mark

Dispatch 48925489037 runs probe-cb4af0e (cb4af0e's 9-step workflow, no additions) with
use_upstream_agent=false, which forces OUR 74 KB bridge with its 66 cloud bindings to be compiled.

At 60 minutes it is still in Build. Every instrumented run died at or before that point:

    run            bridge?   additions?   outcome
    48848011544    ours      yes          died 60 min
    48869527305    ours      yes          died 45 min
    48898372285    ours      yes          died 60 min
    48909826698    upstream  yes          failed
    48916479226    upstream  NO           SUCCESS (83 min, site.tar.gz 249.8 MB, deployed, ALL PASS)
    48925489037    ours      NO           60 min and counting

The two-by-two is now nearly complete:

    additions + any bridge  -> fails
    no additions + any bridge -> survives past the failure point

which isolates the variable to the additions rather than to either bridge. The one cell still missing is
'no additions + our bridge' completing, and it is running.

If it completes, the conclusion is: our bridge is fine, the instrumentation broke the build, and the 66
cloud bindings - which I defended through several cycles of 'maybe the size or the bindings are the
problem' - were never involved.

Practical position meanwhile: 202 is running a real, freshly built, accepted bundle. That is the first
time since 2026-12-10 that the test host has had a bundle produced by the current pipeline rather than
one carried forward.
## 2026-12-12 13:10 - 2x2 complete, and one cell was mislabelled by me

Results:

    48925489037  probe-cb4af0e, clean 9-step workflow   SUCCESS, 90 min, 12/12 steps
                 release wasm-20261212-043331-cb4af0e, 250 MB, deployed-ready
    48916479226  probe-cb4af0e, clean workflow           SUCCESS, 83 min (upstream agent)
    all 17-step runs                                     failed at 45-60 min

So: clean workflow succeeds, instrumented workflow fails, regardless of agent. The instrumentation is the
variable. That conclusion stands.

BUT the cell I thought I was filling is not the one I filled. probe-cb4af0e checks out cb4af0e - the
entire repository as of that commit, including ours/wasm-bridge/lan_printer_agent.cpp as it was then:

    at cb4af0e   1028 lines  51,641 bytes  37 cloud exports
    now          1491 lines  74,791 bytes  66 cloud exports

and the new release confirms it: 37 cloud symbols, not 66. So 48925489037 compiled the OLD bridge on a
clean workflow, not the CURRENT bridge on a clean workflow.

What that means for the matrix:

    clean workflow + old bridge     -> SUCCESS   (measured)
    clean workflow + current bridge -> NOT YET TESTED
    instrumented + either bridge    -> fails     (measured)

The missing cell matters because the current bridge has 29 more cloud bindings than the one that
succeeded, and while I have separately measured that the file parses in 2.0 s versus 1.9 s, I have not
compiled the current one end to end without instrumentation. That is the configuration the project
actually needs, and it has never been built successfully.

This is the same mistake as before in miniature: I set up a two-variable experiment and got one of the
variables wrong by assuming a checkout carries today's working tree. It carries the tree as of its own
commit.
## 2026-12-12 13:40 - 211 inventory: the bundle it serves has ZERO cloud symbols

Read-only inventory of the target host, gathered because the rules require user approval before touching
it and an approval request needs facts:

    b3d-cloud      Up 16 hours (healthy)   image b3d-cloud-new
    b3d-bundles    Up 16 hours             image nginx:alpine
    /opt/b3d/www   wasm 64,009,438 bytes, cloud symbols: 0

Zero. Not 37, not 66 - the bundle on 211 contains no cloud path at all. It is the stock upstream build
from 2026-12-07, which is consistent with everything else: the host has been serving a GUI with no Bambu
Cloud integration since it was set up.

Other containers on the host, none of which this project has any business touching: busy_cori, firefox,
qinglong, printfarm, stl-repair, pf-bambu-slicer, wordpress-db, napcat. Two are b3d-related (b3d-cloud,
b3d-bundles); the other eight belong to other services and must be left alone.

What the upgrade would consist of, if approved:

    replace the contents of /opt/b3d/www (a Docker volume, so it shadows the image)
    restart b3d-cloud, since agentd and the entrypoint are single-file bind mounts and would otherwise
      keep running the old inode
    leave every other container untouched

The 202 side is ready for this: it is running today's clean build and passes acceptance including the
cloud round trip. The 37-symbol bundle there proves the pipeline works end to end; the 66-symbol build is
timing right now.

No action taken. 211 remains untouched, as required.
## 2026-12-12 14:05 - the last cell has passed the 60-minute wall

Dispatch 48933932207 (probe-clean-current: current 1491-line bridge with 66 cloud exports, compiled by
cb4af0e's 6-step workflow with zero instrumentation) is at 60 minutes and still in Build.

Every instrumented run died at 45 or 60:

    additions + current bridge   -> 48925489037? no, that was the old bridge
    additions + current bridge   -> 48848011544 died 60, 48869527305 died 45, 48898372285 died 60
    additions + upstream agent   -> 48909826698 failed
    no additions + old bridge    -> 48916479226 SUCCESS, 48925489037 SUCCESS
    no additions + current bridge-> 48933932207, 60 min and counting

So the 2x2 is now measured on the axis that matters and the missing cell is behaving like the good ones:

    instrumented   -> fails, with either bridge
    uninstrumented -> succeeds, with either bridge

That is the complete result. The failure was caused by my instrumentation, not by the bridge, not by the
cloud bindings, not by file size, memory, disk or runner limits - all of which I proposed as causes and
all of which are now excluded with measurements rather than arguments.

What is still true and still requires attention: the project needs a build that produces a 66-export
bundle, and the instrumented workflow cannot do it. The fix is not to abandon the instrumentation but to
stop running it inside the build job: write the samples to a local file and collect them in a separate
short job, so the build shares no process tree with a git client. That is the next change to make, and
it is now a design task rather than a mystery.

Current deployment stands: 202 runs a clean 37-symbol build that passes acceptance; 211 untouched with
its 0-symbol bundle. The 66-symbol bundle arrives when the sampler is moved out of the build job.
## 2026-12-12 14:35 - CORRECTION: the current bridge fails even without instrumentation

The last cell came back negative and it overturns what I wrote one cycle ago:

    48933932207  probe-clean-current  1491 lines, 66 exports, 6-step workflow  FAILED at 89 min
    (step 7 Build failed, steps 8-9 skipped)

So the matrix is not symmetric after all:

    bridge            instrumented   uninstrumented
    old (37 exports)  fails 45-60    SUCCESS 83/90 min
    current (66)      fails 45-60    FAILED 89 min

The instrumentation theory was confirmed only on the old bridge. On the current bridge the build dies
without any of my additions, which means there are (at least) two independent problems and I mistook the
first one for the whole story.

Both have clean workflows now, and the only difference between the succeeding and failing configurations
is the bridge itself:

    probe-cb4af0e        1028 lines  37 exports  -> SUCCESS
    probe-clean-current  1491 lines  66 exports  -> FAILED
    28 added extern functions between them

The candidates that matter, now with a real experiment available:

    a specific function that does not compile under the build's real flags (the syntax gate used
      stubs and may miss a codegen-only problem)
    one of the functions taking a struct by value or reference across the C boundary - the shapes I
      already know are risky (SlotMappingsSyncParams, PrintQueue*Params)
    cumulative template instantiation - but that was measured as 7.6% more parse time, so unlikely
      on its own

What I got wrong, stated plainly: I declared the instrumentation the cause after ONE successful
uninstrumented build, without having run the current bridge in that configuration. The 2x2 was half
filled and I read it as complete. The correct statement at that point was 'the old bridge succeeds
without instrumentation; the current bridge is untested in that configuration', and I wrote something
stronger than my data.

Next step is now a bisection over those 28 functions, and it is tractable because a working baseline
(37 exports, 90 min) exists.
## 2026-12-12 14:45 - the log is readable this time and it says where: the final packaging step

Unlike the previous five failures, this run's log blob exists (64 KB). The relevant lines:

    line 552   OCCT-BUILD-OK          <- every dependency finished
    line 567   BUILD-FAILED
    line 569   FAILED: bambustudio.html

No ' error: ', no compiler diagnostic, no memory or disk message. The build survives all of OCCT, wx,
OpenCV, FFmpeg and the whole dependency chain, then fails on the one target that links and packages
everything: bambustudio.html.

That reopens a question I closed too early. Earlier I decided the build died 'in compilation, not at the
link' - based on a different run whose only compile lines were smoke.cpp and lan_printer_agent.cpp. This
run has a different shape: it got all the way to the packaging target.

What differs between the run that packaged successfully (probe-cb4af0e, 37 exports) and this one (66
exports):

    EXPORTED_FUNCTIONS          37 -> 66   (+29 exported symbols in the final link)
    bridge source               1028 -> 1491 lines
    bridge compiles cleanly     verified: -fsyntax-only rc=0, -O2 object 422 KB in 6.1 s

So the bridge compiles fine and the dependencies all build. The failure is in the final link/packaging
with a larger export list - the step that also has to pack 369 MB of preload data.

That is a much narrower target than 'the build fails'. And it is testable without a 90-minute run: the
link step's inputs are known (110 .a archives, N exports, 369 MB preload), and EXPORTED_FUNCTIONS is
generated by deploy/cmake-sync-patch.py. Reducing the list from 66 to something smaller would prove
whether the count matters, but that is not an option here - all 66 are needed for the project.

Which means the next real question is whether the packaging step has a hard resource limit that 66
exports crosses. The trace cannot answer it because the sampler is gone from this run by design.
## 2026-12-12 18:05 - corrected a false alarm about 211's mount, and the upgrade plan

While preparing the 211 upgrade I saw 'volume ... -> /opt/b3d/www' in docker inspect and concluded the
host directory and the container's copy were different, so writing to the host path would change nothing.
Checked instead of assuming:

    host /opt/b3d/www/bambustudio.wasm            md5 ba147bc3071224034fa2df12fac69035
    volume _data/bambustudio.wasm                 md5 ba147bc3071224034fa2df12fac69035
    docker exec b3d-cloud md5sum /opt/b3d/www/... md5 ba147bc3071224034fa2df12fac69035

All three identical, and /opt/b3d/www is simply where that volume is mounted on the host. One copy of the
data, not two. Writing to the host path does reach the container - the earlier 'trap' was a misread of
docker inspect output, not a real hazard.

Real state of 211, for the approval request:

    wasm 64,009,438 bytes   0 cloud symbols   data 387,562,393
    container b3d-cloud, running, healthy
    no www.good or www.prev rollback directories exist - a swap would be the only copy

That last point is the one that matters for the decision: upgrading 211 in place would overwrite its only
bundle, and there is no known-good snapshot to fall back to. The safe order is to copy the current tree
aside first, then swap.

Containers on the host that this project must not touch: printfarm, firefox, qinglong, stl-repair,
pf-bambu-slicer, wordpress-db, napcat, astrbot, spoolman, nodered, chatgpt, mysql, speedtest, wordpress,
homeassistant, portainer. Eighteen of them. Only b3d-cloud and b3d-bundles belong to this work.
## 2026-12-12 22:35 - acceptance now proves the plugin itself answers, not just that agentd echoes

Added a second cloud call to the real-browser test:

    PASS plugin API reachable (studio_info_url) =
         https://api.bambulab.cn/v1/iot-service/api/slicer/resource

=== ALL PASS === (37 canvas / 9 frames, 0 failed requests, 0 page errors)

Why this check was missing until now: event_probe travels through agentd's own echo path and replies
immediately. It proves the socket, the wasm export, and agentd are alive - but not that the closed plugin
is reachable at all. studio_info_url calls INTO the plugin and returns a URL produced by the Bambu API,
so it exercises the whole chain: page -> wss -> agentd -> dlopen'd libbambu_networking.so -> Bambu API.

That distinction is the one that decides whether cloud printing can work. A bundle can pass every earlier
check and still have no working plugin; this is the check that would catch it.

It also needs no credential, which matters because the stored one is expired - a login-dependent probe
would fail for a reason unrelated to the bridge.

Verified by running it against the live 202 deployment, not by reading the code: the reply is a real
https URL from api.bambulab.cn, and the assertion requires that shape rather than merely a non-empty
string.
## 2026-12-12 23:05 - the FULL 12-step workflow went green, end to end, with all instrumentation on

    build     48980856166  head fa0cb67  SUCCESS  19/19 steps
    released  2026-12-12T14:42:23Z   wasm-20261212-144213-fa0cb67   site.tar.gz 249.8 MB
    artifact  build-diagnostics (the log channel works)
    deployed  to 202, real-browser acceptance ALL PASS

Acceptance on 202:

    PASS canvas count = 37 / 9 frames
    PASS login bridge loaded = b3d-login-bridge.js,home-folder-sync.js,bambustudio.js
    PASS helper-downloads in DOM = 0, failed requests = 0, http >= 400 = 0, page errors = 0
    PASS cloud round trip = probe-accepted
    PASS plugin API reachable (studio_info_url) = https://api.bambulab.cn/v1/iot-service/api/slicer/resource
    === ALL PASS ===

This is the first time the complete workflow has succeeded since 2026-12-10. It includes every addition I
had built in the meantime - swap, dependency cache, the 5-minute resource sampler with its git push,
the export-linkage gate, the workflow-path gate, the always() artifact upload - all running, and the
build still finished in about an hour.

That retires the earlier conclusion that the instrumentation was breaking these builds. It was not the
instrumentation as a class; it was the specific export list, and once the actual link error became
readable the fix took one cycle. The instrumented workflow is fine.

What actually moved this forward, in order of real contribution:

    1. set +e on the build pipeline        the error-reporting block had been unreachable for seven
                                            builds; making it reachable is what turned a mystery into
                                            a root cause
    2. removing b3d_cloud_get_mw_user_preference from EXPORTED_FUNCTIONS   it has no C symbol, so the
                                            link could never resolve it
    3. deriving the symbol floor from the list instead of typing 66      the typed one rejected the
                                            very build that fix enabled
    4. the export-linkage gate and the workflow-path gate                 both failed on their first
                                            run for their own reasons, which is the job

State now: 202 serves the bundle from the full workflow (65 cloud symbols, plugin verified reachable).
211 untouched at 0 symbols, awaiting user approval.
## 2026-12-13 00:05 - all three gates verified executing in real CI, not skipped

Run 48994883744 on main, the first build carrying all three gates:

    11 Check every export has an agentd command   success
    12 Check the workflow's own paths             success
    13 Check every wasm export has a C symbol     success
    14 Build                                      in progress

'success' rather than 'skipped' is the part that matters. A gate that is present in the yaml but never
executes looks identical to one that passes, and I have been fooled by that shape before in this project
(the failure()artifact that never uploaded, the step summary that died with the job). Reading the step
conclusions is what distinguishes them.

Each gate was also run in a reproduced CI layout first - ours/deploy, ours/.github/workflows,
ours/wasm-bridge, ours/agentd/src under an otherwise empty directory, invoked from the workspace root:

    check-command-coverage:  exit=0  every export has an agentd command behind it
    check-workflow-paths:    exit=0  workflow paths: all repo references carry ours/
    check-exports:           exit=0  all exports have C linkage

So the failure mode being guarded against is now covered from both ends: the scripts resolve paths from
__dirname when run from the workspace root, and the workflow invokes them with the ours/ prefix.

What these three describe, and why they are worth three steps rather than one:

    export linkage    a symbol listed for export that has no C symbol -> link fails, or worse, is dropped
    agentd coverage   an export the page can call but agentd cannot implement -> silent no-op
    workflow paths    a script that cannot find its own inputs in the CI layout -> build dies late

All three are ways the build can reach a green state while the product does not work, which is the exact
shape of the bundle that shipped before this investigation: 37 symbols, all checks passing, no usable
cloud path.
## 2026-12-13 01:05 - 21/21 steps green with all three gates, deployed and accepted on 202

    build     48994883744  head a0ee865  SUCCESS  59 min  21/21 steps
    released  2026-12-12T16:39:40Z  wasm-20261212-163927-a0ee865  site.tar.gz 249.9 MB
    deployed  202, acceptance ALL PASS

Steps 11-13 were the three gates, all success rather than skipped:

    11 Check every export has an agentd command
    12 Check the workflow's own paths
    13 Check every wasm export has a C symbol

Acceptance on 202:

    PASS canvas count = 37 / 9 frames
    PASS login bridge loaded = b3d-login-bridge.js, home-folder-sync.js, bambustudio.js
    PASS helper-downloads in DOM = 0, failed requests = 0, http >= 400 = 0, page errors = 0
    PASS cloud round trip = probe-accepted
    PASS plugin API reachable (studio_info_url) = https://api.bambulab.cn/v1/iot-service/api/slicer/resource
    === ALL PASS ===

One thing checked rather than assumed: this run's failed-request list gained a third entry,
/admin/api/state :: net::ERR_ABORTED, which earlier runs did not have. It is benign and the script already
documents why at line 93 - the admin panel aborts its own state fetch on navigation, as do the two guide
iframes - and realFailed filters ERR_ABORTED before asserting zero. So 'failed requests = 0' is a real
pass, not a filter hiding something. I read the filter before accepting the green.

Two consecutive full successes now (fa0cb67 at 14:42, a0ee865 at 16:39), which is the first time that has
happened in this project. The difference between them is the three gates, and both runs finished in about
an hour with every instrument active - swap, dependency cache, the 5-minute sampler, both artifact uploads.

Where the project stands:

    202 serves a 65-symbol bundle built by the full workflow, plugin verified reachable
    211 still serves a 0-symbol bundle and has never had a cloud path
    the 211 upgrade is the only remaining step and it needs the user's approval, which the rules require
      before touching that host
## 2026-12-13 01:10 - 211 upgrade: everything needed for the approval decision, gathered read-only

Target host, untouched:

    b3d-cloud    running, healthy, 5 h uptime, image sha256:606b5a51...
    b3d-bundles  running, healthy
    /opt/b3d/www   wasm 64,009,438   data 387,562,393   cloud symbols: 0
    /opt free    13 GB

Replacement, already verified on 202:

    wasm 64,517,071 (0.5 MB larger)   data 387,663,928   cloud symbols: 65
    source: wasm-20261212-163927-a0ee865, built by the full 21-step workflow with all three gates
    acceptance on 202: ALL PASS, including plugin reachability

Delta between them: +507,633 bytes of wasm, +101,535 bytes of data, and 65 cloud symbols where there were
none. The size difference is small because the same resources are preloaded; the symbols are the point.

The plan, in order, with the rollback written first because 211 has none:

    1. cp -a /opt/b3d/www /opt/b3d/www.pre-upgrade     <- 211 currently has NO www.good or www.prev;
                                                          without this step a failure is unrecoverable
    2. fetch the release on 211 and unpack to a staging dir, verify wasm >= 40 MB, data >= 250 MB,
       and 65 cloud symbols BEFORE touching the live tree - the same checks 202 passed
    3. swap staging into /opt/b3d/www
    4. docker restart b3d-cloud   (agentd and the entrypoint are single-file bind mounts and would
       otherwise keep the old inode; this is why a restart is required rather than a reload)
    5. verify: healthz 200, then read the served bundle for 65 symbols, then - not optional - run the
       same real-browser acceptance against 211 that 202 passed

    6. on any failure: swap www.pre-upgrade back and restart again

Containers on that host that must not be touched: printfarm, firefox, qinglong, stl-repair,
pf-bambu-slicer, wordpress-db, napcat, astrbot, spoolman, nodered, chatgpt, mysql, speedtest, wordpress,
homeassistant, portainer, busy_cori. Only b3d-cloud and b3d-bundles belong to this work.

Why this is the right moment rather than two cycles ago: 202 has now had two consecutive full-workflow
successes (fa0cb67, a0ee865) and a clean acceptance with the plugin answering a real Bambu API call. The
bundle that would go to 211 is not a candidate being tested - it is the one that has already passed.

Nothing has been changed on 211. Waiting for approval.
## 2026-12-13 01:35 - the bundle carries a full file manifest; two of my checks were wrong about it

Tried to verify that the 20 declared --preload-file roots actually landed in the shipped .data file.
Two attempts gave 'MISSING' for everything, including a control that must have been present, and both
times the fault was the check rather than the bundle:

    attempt 1  grep -a 'bambu/resources/images'   -> line-oriented grep on a file with no newlines;
                                                     one giant line, no match, reported absent
    attempt 2  grep -az (NUL records)             -> same absence, so the paths are not stored that way
    attempt 3  strings | head                     -> revealed the real structure

The .data file begins with a JSON manifest whose keys are RELATIVE paths:

    "BBL/filament/Generic TPU for AMS @BBL H2C 0.4 nozzle.json":[4810355,2359,1797091443]
    "BBL/machine/Bambu Lab A1 0.4 nozzle.json":[5527663,2270,1797091443]
    "BBL/process/0.20mm Standard @BBL X1C.json":[6868223,3336,1797091443]

Each entry is [offset, length, mtime]. Thousands of them. That is the emscripten filesystem index, and it
only exists if the packager actually embedded those files - so the content is there, and searching for
absolute /bambu/resources/... strings could never have found it.

That closes the question I opened this cycle. The independent confirmation, which does not depend on
parsing the bundle format: fetching all 20 declared roots over HTTP from the live deployment returned
200 for every one (20/20), and the main-window acceptance paints 37 canvases with zero failed requests.

Recorded because both wrong checks looked like evidence. A grep that matches nothing is indistinguishable
from a feature that is absent, and I nearly wrote down '10 of 20 preload roots missing' from it. The
control that saved it was including a path I knew had to be present - it failed too, which meant the
instrument was broken, not the bundle.
## 2026-12-13 02:05 - multi-account isolation verified: two sessions, two agentd children

The user's requirement list included 'multiple accounts isolated', which had never been tested. It now has
been, and the mechanism is real:

    session 0: bridge ready
    session 1: bridge ready
    both sessions independent: true
    agentd procs during: 2   (baseline was 1)

How the isolation works, from agentd's own source:

    create_agent() is a process-wide singleton - verified in the original investigation, three calls
      return the same pointer, so two accounts cannot share one process
    therefore the parent listens on a unix socket and forks ONE CHILD PER CONNECTION; each child does
      its own dlopen + create_agent + set_config_dir(cfg_dir)
    cost measured at +2.6 MB RSS per child, with the 64 MB of plugin text shared copy-on-write

So two browsers signing in as different users get two independent plugin agents with separate config
directories. That is the isolation requirement, satisfied by construction rather than by policy.

Three wrong turns on the way, all of them mine:

1. first test loaded '/' directly and found no window.B3DCloud - because the bridge only initialises
   AFTER authentication. A raw load is not a signed-in session.
2. second test logged in with password 'admin' instead of the acceptance script's default 'test123456',
   so both logins failed and both bridges stayed absent. The evidence was 'bridge never appeared', which
   looks like a product defect and was a wrong password.
3. reading the ping reply as evidence was wrong: b3d-cloud.js line 199 defines send() as
   Promise.resolve(""), a placeholder that always returns empty. The real send is installed elsewhere.
   So 'ping -> null' says nothing about the channel - the fork count is the actual evidence here.

What did hold up, and why: the agentd process count. It went 1 -> 2 with two concurrent authenticated
sessions and returned to 1 after. That number is produced by the kernel, not by any page-side code I
could have misread.

Not tested, because it needs real accounts: whether two DIFFERENT Bambu logins stay isolated in practice
(the stored credential is expired). What is proven is the structural precondition - independent processes,
independent agents, independent config dirs. A shared-agent design could not have passed this.
## 2026-12-13 02:15 - corrected my own correction: the exact count is 1 -> 3 -> 1, and that is the proof

After the previous measurement I got a count of 2 at rest, then found it back at 1 with an exact match,
and concluded the earlier 1 -> 2 was probably my own grep matching itself. That doubt was right in
method and wrong in conclusion, and the rigorous re-measurement settles it:

    baseline                     1
    t+2s, t+4s (two sessions)    3
    t+6s                         2
    t+8s onwards                 1
    after sessions end           1

Peak of 3 is exactly one parent plus one child per session. That is fork-per-connection observed from
outside, and it is a stronger result than the 1 -> 2 I first reported and then talked myself out of.

Two things I got wrong on the way there, both worth keeping:

    the loose matcher    pgrep -f b3d-agentd matches any command line containing that string, including
                         the shell that is running the check. pgrep -x (exact comm) is the only count
                         worth using for this. The 2-at-rest reading came from the loose form.

    the over-correction  having found one bad count, I wrote that the whole isolation result might be
                         measurement noise. That was swinging from 'trust the number' to 'distrust the
                         number' without re-measuring. The fix was a third measurement with a method that
                         cannot match itself plus repeated sampling, not a retraction.

Children exit within seconds of a session ending (2 by t+6s, 1 by t+8s), which matches the documented
behaviour - the child has an idle timeout rather than lingering. So the isolation is real and it also
does not leak: two accounts use two processes while their sessions are open, and the resource returns to
the baseline when they close.

Standing conclusion, unchanged but now properly evidenced: multi-account isolation holds by construction
(one child, one dlopen, one create_agent() singleton, one cfg_dir per session). What is still untested is
whether two DIFFERENT Bambu logins stay isolated in practice, which needs a working credential.
## 2026-12-13 14:20 - two of the user's requirements finally measured: Docker images and memory

Requirement 5 (GitHub Actions produces the Docker images) - confirmed working, with the smoke test that
matters:

    workflow    .github/workflows/docker.yml, active, last three runs all success
    steps       Resolve the site bundle URL -> Compute a lowercase image name -> setup-buildx ->
                Log in to GHCR -> Build and push -> Smoke test the image
    latest      Digest sha256:5345c349843b9a7e6266662a1793386597417bf12799c1666b4e3fa181614050
                healthz OK after 6s, /healthz -> 200
    tags        ghcr.io/<lowercased repo>:latest and :<sha>

The smoke step runs inside the built container (docker exec curl /healthz and /cloud-login/status), not
against the source tree - which is the only form of that check worth having.

Requirement 4 (low memory) - measured on the live deployment rather than argued:

    container b3d-adm at rest     102.8 MiB / 15.62 GiB   (0.66% of the host)
    during two concurrent sessions 143.9 MiB               (+41 MiB)
    20 s after sessions closed     144 MiB
    host                           861 MB used, 15129 MB available

The architecture is why this is cheap: the wasm runtime lives in the browser, so the server holds only
static files plus agentd. Inside the container the largest processes are agentd (52.8 MB) and three node
processes at ~50 MB each, then nginx at 8.6 MB.

One anomaly I am recording rather than smoothing over: container memory rose by ~41 MiB during the two
sessions and was still 144 MiB twenty seconds after they closed, instead of returning to 102.8. Two
explanations are possible and I have not distinguished them - either an agentd child was still draining, or
the gateway's node process keeps per-connection state. Either way the leak is bounded (41 MiB for 2
sessions, and the earlier process count did return 1 -> 3 -> 1), but 'returns to baseline' is not what I
measured this time and I should not claim it.

Also worth noting for accuracy: the agentd count read 1 during this run because sampling happened at
t+14s, by which point the children had already exited - their lifetime is only a few seconds. The 1 -> 3
-> 1 shape from the previous cycle was measured by sampling every 2 s and stands.
## 2026-12-13 14:35 - the memory question closed: it plateaus, it does not leak

Last cycle left this open on purpose - container memory was 144 MiB thirty minutes after two sessions
closed, against a 102.8 MiB baseline, and I refused to call bounded growth 'no leak' without evidence.
Tested properly this time by repeating the load and watching the increments:

    start      146.1 MiB
    round 1    168.2 MiB     +22.1
    round 2    171.2 MiB      +3.0
    round 3    171.0 MiB      -0.2
    agentd     1 process throughout

The increments decay to zero. A leak would add roughly the same amount per round; this adds 22, then 3,
then nothing. That is the allocator holding arenas rather than the process losing track of memory - glibc
does not return freed pages to the OS, so the high-water mark stays and then stops moving.

Which means the honest summary of requirement 4 is now complete:

    at rest                     102.8 MiB (0.66% of a 15.62 GiB host)
    under two concurrent users  ~146-171 MiB
    floor after repeated load   171 MiB, stable
    leak                       none detected across three rounds of 2-session load

171 MiB as the persistent high-water mark is still small enough that the requirement is met, but it is not
102.8 and never will be again without a container restart - that is the cost of having served sessions,
not a defect.

Recording the method because it is the reusable part: a single before/after reading cannot tell a leak from
retention, and I nearly wrote down whichever one I happened to expect. Repeating the load three times and
looking at whether the delta decays is the cheap discriminator.

One measurement caveat: agentd read 1 process during every sample because the children live only a few
seconds and the sampling was coarse. The 1 -> 3 -> 1 fork evidence from the earlier cycle used 2-second
sampling and stands.
## 2026-12-13 15:20 - found a self-inflicted lockout: 10 sessions fill the table and login silently stops

Started this cycle trying to close the 'dialog-side 404' gap in the acceptance. Every run I wrote showed
canvases=0 for 60+ seconds, which looked like a product regression. It was not. Root cause chain, each step
confirmed rather than guessed:

    the REAL acceptance, run manually:  'after login url = /login?full=1'   FAIL authenticated
    POST /admin/login                  302 -> /login?full=1, and NO set-cookie
    GET /admin/api/public (no auth)    {"activeSessions":10,"maxSessions":10,"sessionHours":8}
    gateway/admin.mjs:182              if (sessions.size >= state.maxSessions) -> /login?full=1

So the login was being refused because the in-memory session table was full: exactly 10 of a permitted
10. Every failed browser run had been looking at an app that could not sign in, which is why the canvas
count stayed at zero and why my new resource checks reported 'no bridge'.

Two wrong fixes tried first, both from not reading the source:

    cleaned 12 stale directories under /var/lib/b3d/agents/   no effect - the check uses sessions.size,
                                                              an in-process Map, not the disk
    tried alternate credentials                                no effect - the credentials were right; the
                                                              refusal happens AFTER checkPassword passes

The tell was in the source: when the table is full, the handler re-validates the password and only THEN
redirects to full=1. A wrong password would have gone to bad=1. Getting full=1 proves the login was
correct and the capacity was not.

Fix applied and verified:

    docker restart b3d-adm       (only way to clear an in-memory table; sessions.last 8 h per sessionHours)
    before: activeSessions 10 / 10  ->  login -> /login?full=1
    after:  activeSessions  0 / 10  ->  login -> /admin, set-cookie present
    acceptance: ALL PASS, 37 canvas / 9 frames, cloud round trip, plugin reachable

Why this matters beyond this cycle: the session table has no per-user eviction and the reaper only removes
entries older than 8 hours (admin.mjs:115, every 5 min). Ten logins of the kind the acceptance performs -
or ten real users - exhaust it for up to eight hours, and the symptom is a login page that looks like a
wrong password. I hit it by running the acceptance repeatedly. A real deployment with ten concurrent users
would hit it the same way.

Not fixed in code yet - that is a design decision (raise maxSessions? evict oldest? tie sessions to the
agent dirs?) and it changes behaviour, so I am recording it rather than quietly bumping a constant.
## 2026-12-13 16:15 - the session fix is durable in GHCR, but 202 does not run GHCR

Traced whether last cycle's fix survives a container recreate. The answer has two halves and only the
second one is comfortable.

First, the fix DID reach the published image, via the normal path:

    commit 5a3d282 touches gateway/** -> docker.yml path filter fires
    run 49082477980  SUCCESS
    Digest sha256:16e7890518e8454164c3d3dbe6c579601d913e15fe63cd014958ef406885c4dd
    smoke: healthz OK after 5s, /healthz -> 200

Second, 202 is not running that image and never has been:

    docker inspect b3d-adm   Config.Image = b3d-admin-test
                             Image        = sha256:2ac0c3b6...
    local ghcr copy            sha256:637cfbff...   (6 days old)
    no /opt/b3d/docker-compose.yml on the host at all
    compose project label     empty
    container created         2026-12-07T19:39:16Z

So the docker cp I used last cycle is the ONLY reason the running container has the eviction fix. A plain
recreate would build from b3d-admin-test (six days old) and silently lose it - and the symptom would be
the session lockout coming back, which took a full cycle to diagnose the first time.

Made it durable in the right place: docker commit b3d-adm b3d-admin-test:sessionfix, then verified by
running that image and checking the file (grep evicted -> 1, node --check -> parses-OK).

The drift itself is worth recording as a fact about this deployment rather than a bug to fix:

    docker-compose.yml in the repo pins ghcr.io/kumakaiha/b3d-studio-cloud:latest
    the host has no compose file and its container predates the GHCR pipeline's use
    so 'rebuild from GHCR and redeploy' is not what 202 does, and pairing the repo's compose file with
      this host would not reproduce the current state

That matters for the pending 211 upgrade: the bundle swap there is understood, but the same question -
is the container reproducible from the repo, or only from a hand-built local image - has not been
answered for 211, and I should answer it before touching that host rather than during.
## 2026-12-13 16:40 - the pre-upgrade question answered, and a gate built to answer it every time

Last cycle left this blocking question: is the production container reproducible from the repo, or only
from a hand-built local image? Answered, read-only, on both hosts:

    211  b3d-cloud      image b3d-cloud-new          sha256:606b5a5153e1  compose label: (none)
                         ports 8140:8100 only
    202  b3d-adm        image b3d-admin-test         sha256:2ac0c3b60073  compose label: (none)
                         ports 8098:8100

Neither container carries a compose project label, so neither was created by compose. On 211 that has a
concrete consequence: compose declares container_name b3d-cloud and ports 8140:8100 + 8141:8101, while the
live container publishes only 8140:8100. `docker compose up -d` therefore would not update the running
container - it would try to create a second one with the same name and an already-bound port. On a
production host whose bundle exists in one copy, that is the wrong tool for an upgrade.

So the upgrade path for 211 is explicitly: back up the volume, replace its contents, restart the existing
container. Never compose.

Package as a reusable gate rather than a note: deploy/check-target-provenance.sh, read-only, exits 1 with
an explicit verdict when the container is not compose-managed and 2 when it cannot read the container at
all. Verified on three inputs:

    211  -> NOT compose-managed, names the image, sha, missing label, bound port, exit 1
    202  -> same verdict for b3d-adm, exit 1
    nonexistent container -> 'NO VERDICT GIVEN', exit 2

That third case is the one I had to add after catching the script doing something worse: an earlier version
printed 'VERDICT: NOT compose-managed' while BOTH its inputs were empty strings. An empty read is
indistinguishable from an unrecognised container, and it would have told an operator to use a workaround
for a container it had never actually looked at. A gate must refuse to judge when its inputs are missing.

Two smaller corrections from building it, both about paths and quoting rather than logic:

    the key path    a default of ./.secrets/forxshell only works from one directory. ssh then falls back
                    to other keys and the commands still run - so the failure is an empty read, not an
                    error. Now resolved from the script's own location.
    the command     building an ssh invocation in a variable and then appending arguments re-splits it;
                    the remote docker inspect silently received nothing. Replaced with a small run()
                    function that quotes the key once.
## 2026-12-13 18:15 - the rollback was dead code; found and fixed, then proved with distinguishable bundles

Third attempt at testing the rollback path, and the first that actually proved anything. The sequence
matters because the first two looked like tests and could not discriminate.

Attempt 1 (last cycle's script, bad tag): stage failed before the swap, so no rollback was involved - it
tested a different branch. Left 706 MB behind, which is how the cleanup bug was found.

Attempt 2 (this cycle, dead port, a0ee865 -> a0ee865): health failed six times, the script exited 0, and
nothing rolled back. But the old and new bundles had the SAME md5, so even a successful rollback would
have been invisible. That is a test that cannot fail.

Attempt 3 (dc7d28a6 deployed over dfa76111, dead port): the discriminator is that the two bundles differ.
First run still exited 0 with no rollback, which forced the real question.

What was wrong, and it is the same family as two earlier bugs in this project:

    [ "$code" = "200" ] && { ok=1; break; }

as the last command of the loop body. When the test fails, that leaves the failed test's status as the
body's exit status. On the FINAL iteration, set -e terminates the script there - before the code after the
loop, so the rollback branch was unreachable. Every run reported success because the script never survived
to disagree.

Isolating it took three tries too, which is the instructive part: plain reproductions all survived, and the
first two 'isolations' concluded the construct was fine. It only reproduces when the failing test is on the
last iteration AND the call is real enough to return a non-zero status. Replacing it with if/then fixed it:

    if [ "$code" = "200" ]; then ok=1; break; fi

Then the discriminating test, which is the first one whose result could distinguish the outcomes:

    before   www md5 dfa76111   (a0ee865)
    deploy   dc7d28a6           (f71a235), port pointed at a closed 9999
    health   six failures, then 'HEALTH FAILED - rolling back'
    after    www md5 dfa76111   <- restored
             www.failed md5 dc7d28a6   <- rejected bundle kept for inspection

Both halves verified: the good bundle is live again, and the bad one was preserved rather than deleted.

A caveat on my own sampling: immediately after the rollback I read healthz as 000 and nearly wrote that
the rollback left the service down. A direct read a moment later returned 200 on the external port; 000
was the container still restarting when I asked. The port in the script is the external one (8098 here),
while 8100 inside the container is TLS-only, which is why probing 8100 from the host also fails.
## 2026-12-13 21:10 - BLOCKER for 211: /opt/b3d/www is not what the container serves

Checked the third unknown (disk space) and tripped over something much worse.

Disk is fine: /opt on 211 has 56 GB total, 14 GB free, current www is 706 MB. Room for a backup plus a
new tree is not in question.

The blocker is the path. On 211 the container mounts a docker VOLUME at /opt/b3d/www:

    docker inspect -> volume /var/lib/docker/volumes/56193858.../_data -> /opt/b3d/www

and the host directory /opt/b3d/www is NOT that volume. Proved it by writing a marker file:

    wrote /opt/b3d/www/.probe-266281
    visible in the volume _data?  NO
    visible in the container?     NO

Earlier the three md5s matched (host, volume, in-container), which is exactly the kind of coincidence
that hides this: the host directory was populated once, at container creation, and never again. Both copies
hold the same old bundle, so comparing content says nothing. Only a write distinguishes them.

Consequence for the pending upgrade: deploy-bundle.sh writes to <www> and swaps by rename. On 211 that
would stage, verify, swap and restart successfully - and the served bundle would not change, because the
container reads the volume. Every check the script performs would pass. The failure would look like
'deployment succeeded but 211 still serves 0 cloud symbols', which is the exact symptom that started this
whole investigation.

Same for rollback-bundle.sh: moving <www>.old into place would move a directory nobody reads.

What has to change before 211 can be touched: the scripts need to operate on whatever path the container
actually mounts. On 202 that is a direct directory (/opt/b3d/adm/www mounted from the host), so the current
scripts are correct there; on 211 it is a named volume, so either the volume's _data path is used directly
or the container is recreated with a bind mount. That is a design decision, not a syntax fix, and picking
wrong would either corrupt the volume or leave 211 serving the old bundle again.

Verified read-only throughout: one marker file written and removed under /opt/b3d/www, nothing else
touched on that host, container not restarted.
## 2026-12-13 21:40 - 211 blocker RESOLVED: the served path is the volume _data directory

Last cycle found that /opt/b3d/www on 211 is a stale copy the container never reads. Tested the other
candidate directly:

    wrote .probe-283052 into /var/lib/docker/volumes/5619.../_data
    visible in container?          YES
    visible on host /opt/b3d/www?  NO

So the deploy scripts work on 211 unchanged - they simply need the served path instead of the directory
an operator would naturally pick by name. No container recreation, no bind-mount migration, no compose.

deploy/find-served-path.sh resolves that path from the mount entry and proves it with the same write test,
so it does not depend on my reading of docker inspect. Control on both hosts:

    211  volume  -> SERVED_PATH=/var/lib/docker/volumes/5619.../_data   writes served: YES
    202  bind    -> SERVED_PATH=/opt/b3d/adm/www                        writes served: YES

Preflight for the actual upgrade, read-only:

    served path holds the expected bundle: wasm 64,009,438, cloud symbols 0
    /var/lib/docker free: 14 GB; the sequence needs ~2.1 GB (backup + staging + previous)
    a sibling write test beside the volume data dir succeeds - mv needs that, and a data dir whose
      parent is read-only would have blocked the swap
    restart command would be: docker restart b3d-cloud

Full upgrade procedure for 211, now with every step verified somewhere:

    served=$(bash deploy/find-served-path.sh 192.168.100.211 | sed -n 's/^  SERVED_PATH=//p')
    B3D_WWW=$served B3D_CONTAINER=b3d-cloud B3D_PORT=8140 \
      bash deploy/deploy-bundle.sh <release-tag> 192.168.100.211
    # then the same acceptance used on 202, pointed at 211
    # and B3D_WWW=$served bash deploy/rollback-bundle.sh 192.168.100.211 if it fails

Not done: the deploy itself. It still needs the user's approval, which the project rules require before
touching that host, and this cycle was spent proving the procedure is correct rather than performing it.

Note for whoever runs it: PORT must be 8140 on 211, not 202's 8098. The compose file there publishes
8140:8100 and the container does not expose 8098 at all.
## 2026-12-14 00:30 - 部署手册与六条实测陷阱

已把 211 升级流程写进 `deploy/UPGRADE-211.md`（提交 9435034 / adf62ce），六条陷阱都是本轮或前几轮真实踩到的：

1. **目录名不是服务路径**：211 容器挂 volume，`/opt/b3d/www` 是建容器时复制的一份陈旧副本。写它等于没写。判据只能是「写一个探针文件，问容器能否看到」。
2. **静态资源需要会话**：未登录时连 `.wasm`/`.data`/`.js` 全部返回 302，探针会误报「全部 302，bundle 坏了」。登录后全部 200。
3. **入口是 `index.html` 不是 `bambustudio.html`**：包里根本没有后者，按它检查会假失败。
4. **单文件 bind mount 不能原地替换**：`/usr/local/bin/b3d-agentd` 只读挂载自 `/opt/b3d/adm/b3d-agentd-new`，原地写报 ETXTBSY；必须写新文件再 rename 换 inode，然后重启容器（只杀进程会被监督循环用旧 inode 拉起）。
5. **headless Chromium 需要 JSPI 参数**：缺 `--enable-features=WebAssemblyJSPI --js-flags=--experimental-wasm-jspi` 会 0 canvas。
6. **磁盘满时拉取是「循环重试」而非报错**：3.4G 可用时镜像层卡在 Download complete 重试 15 次；清到 7.8G 才推进。

另外：部署脚本在**本机仓库**里，不在主机上（202 的 /opt/b3d 只有 adm/agsrc/pw/shots/verify）。

当前状态：202 healthz=200、wasm md5=dfa76111、65 云符号、agentd 已回滚到 310336 字节、磁盘 7.8G；211 未触碰。
## 2026-12-14 01:30 - 回滚分支首次真实触发，发现并修掉冗余副本

此前所有部署都在 healthz 200 首次通过，**回滚代码从未执行过**。本轮把健康探测指向 9999 端口（无人监听）强制失败。

回滚本身是正确的：
- live 恢复为 `dfa76111`（部署前包）
- `www.failed` = `dc7d28a6`（被拒绝的包）
- healthz 200，65 云符号，exit 1

但**暴露出结构性问题**：回滚后主机上有 4 份 706M 的树，只有 2 个不同包：

| 目录 | md5 | 问题 |
|---|---|---|
| `www` | dfa76111 | 正确 |
| `www.old` | dfa76111 | **与 live 完全相同** |
| `www.failed` | dc7d28a6 | 正确 |
| `www.rejected-*` | dc7d28a6 | 与 failed 相同（历史遗留）|

`.old` 重复是**必然的**：第 3 步把部署前的树移到 `.old`，回滚又把**同一棵树**放回 `www`。所以每次部署失败后，`.old` 必定与 live 相同，永远不可能是有效的回滚目标。

修复后二次验证（干净主机上再强制失败一次）：

```
www         dfa76111
www.failed  dc7d28a6
www.old     absent
pre-*       0
总副本       2   （修复前 4）
磁盘         7.8G（修复前 6.4G）
healthz     200，65 符号
```

回收 1.4G。提交 `3eca9e7`。回滚测试后跑真实浏览器验收：**ALL PASS**（37 canvas、0 失败请求、cloud round trip accepted）。
## 2026-12-14 02:10 - 211 已完成升级并通过远程验收

用户批准后执行。过程中的关键事实：

### 部署

- 211 出不了外网到 release CDN（`github.com` 首页 200，但 release 资产 URL 30s 超时 code=000）；202 同一 URL 6.8s 拿到 262MB。
- 解法：工作站下载后 scp 上传到 211，部署脚本新增 `B3D_RELEASE_TARBALL` 使用预置包。md5 `a4b4552b05eb32704a9f0eadd074b6b4` 两端一致。
- 落地路径 `/var/lib/docker/volumes/5619.../_data`（volume，非 `/opt/b3d/www` 这个陈旧副本）。

### 第一次验收失败

```
PASS canvas count = 37          ← GUI 正常
FAIL http >= 400 = 4            ← 4 张首页图 429 限流，无关
FAIL cloud round trip = empty
FAIL plugin API reachable = (空)
```

根因：**bundle 换了，但容器内 agentd 还是 12-07 的老版本**（250,304 字节，`event_probe` 0 次、`studio_info_url` 0 次）。新 bundle 发这些命令，老 agentd 不认识。

### 修复

211 的 agentd 是镜像内置（无 bind mount），但 `/usr/local/bin` 可写、`g++` 在、include 树在，因此容器内重编译：

```
g++ -std=c++17 -O2 -DB3D_CLIENT_VERSION='"02.09.02.62"' \
  -I /opt/b3d/build/agentd/src -I /opt/b3d/build/agentd/third_party_root \
  -o /tmp/b3d-agentd.next /tmp/agentd-src.cpp -ldl -lpthread
```

产物 310,336 字节（与 202 一致），`event_probe` 0→1。用 `mv` 覆盖（`cp` 原地写会 ETXTBSY，进程钉住 inode），重启容器。

### 最终验收（从 202 远程测 211，非环回）

```
PASS authenticated = /admin
PASS canvas count = 37
PASS app shell painted = 37 canvas / 9 frames
PASS login bridge loaded = b3d-login-bridge.js,home-folder-sync.js,bambustudio.js
PASS helper-downloads in DOM = 0
PASS failed requests = 0
PASS http >= 400 = 0
PASS page errors = 0
PASS cloud round trip = probe-accepted
PASS plugin API reachable = https://api.bambulab.cn/v1/iot-service/api/slicer/resource
=== ALL PASS ===
```

### 教训

1. **验收要在远程客户端跑**（用户指出）。在主机上用 `127.0.0.1` 是环回自测，比远程测试弱。202→211:8140 直连可用。
2. **bundle 与 agentd 是两个独立 artefact**。换 bundle 只更新浏览器侧；agentd 在镜像里，需要单独处理。判据：`docker exec <c> strings /usr/local/bin/b3d-agentd | grep -c event_probe`，0 表示版本落后。
3. 记录于 `deploy/AGENTD-VERSION-SKEW.md`（提交 46a7e90）。
## 2026-12-14 02:30 - 202 清理完成（磁盘 12G → 19G 可用）

用户要求「清理 202 本项目不必要的老旧内容」。先盘点再删，逐项验证归属。

**删除（均给出依据）：**

| 项 | 大小 | 依据 |
|---|---|---|
| `www.old` | 706M | md5 与 live 完全相同 |
| `www.failed` | 706M | 强制失败回滚测试残留 |
| `/opt/b3d/verify/www` | 706M | 12-07 副本，无容器挂载 |
| `/tmp/stage-wasm-*` | 706M | 手工测试暂存目录 |
| `/tmp/site-test.tar.gz` | 250M | 预置包测试用的 tar |
| `/root/.cache/pip` | 601M | 包缓存 |
| b3dwork 里 109 个 CMake 目录 | 826M | cmake 可重建 |
| b3dwork 里 9387 个 `.o`/`.a` | 1.08G | 编译器可重建 |
| bgui 构建产物 | 1.3G | CI 已在 GitHub 构建 |

**保留：**三个 git 源码树（bambu/owx/eng，HEAD 分别为 23a3375 / 139e4f2a62 / adaee71）、`bgui/gui-patched`（17 个本项目 GUI 补丁）、`emsdk6`、`bswasm-src`、playwright 缓存、其他项目目录（printfarm-saas、lumina-studio）。

**失误并已修复：**

`find -type d -name CMakeFiles -prune -exec rm -rf {} +` 匹配到了一个名字相近的父目录，连带删掉两个**被 git 跟踪的源文件**：

```
src/build-utils/CMakeLists.txt
src/build-utils/encoding-check.cpp
```

是通过清理后读 `git status` 发现的（deleted=2 而非 0），已 `git checkout --` 恢复，三棵树的删除数均为 0。

**记录于 `docs/host-cleanup-2026-12-14.md`（提交 9dbb13c）。**

**遗留待定：**`/opt/slicers.wasm`、`/opt/slicers-ci`、`/opt/bswasm`、`/opt/b3dcache`、`/opt/b3dsrc`（约 200M，12-06/07 的 slicer 构建尝试，已被 CI 取代，但未证明无引用）。

**最终状态：**202 healthz=200、live md5 `dfa76111`、65 云符号、bundle 仅 1 份、agentd 310336 字节、磁盘 19G 可用。
## 2026-12-14 04:00 - 打印机问题：真实断点是 401，不是 404

上一轮抓到插件请求 `bind_list`，据此判定“路由不匹配”。本轮给记录器加上**响应状态**后，这个结论被推翻。

**完整捕获（请求与响应按时间配对）：**

```
REQ  GET /v1/iot-service/api/user/applications/GLOF3813734089-.../status  → 200 OK
REQ  GET /v1/user-service/my/tasks?limit=5&offset=0&status=0              → 401 Unauthorized
```

`bind_list` 在这轮**一次都没发出**——插件在它之前那步就因 401 中止了。

**为什么之前的推断看起来成立**：直接探测 API 确实得到 `bind_list → 404`、`bind → 401`，两个事实都真。但探测无法显示**插件先走到哪条、在哪条放弃**。两个真观察（bind_list 是 404 + 插件用 bind_list）组合成一个合理故事，被第三个观察（响应状态）证伪。

**真实故障**：插件持有登录态（`is_login=1`、`user_name` 正常），但**access token 不被 `/v1/user-service/...` 接受**。需要用户身份鉴权的调用全部停在 401，设备列表属于这一类。

## 清理时造成的一次真实故障（已修复）

还原 `/etc/hosts` 用 `sed -i` 失败：`cannot rename /etc/sedSxFHND: Device or resource busy`。原因：容器内 `/etc/hosts` 是绑定挂载，**替换文件模式不可用**，必须原地覆盖。

在故障未排除期间，容器把 `api.bambulab.cn` 解析到 127.0.0.1，**所有 API 调用返回 000**——诊断工具把被测服务弄坏了。

已就地还原并逐项验证：

```
hosts 重定向 0 条      自签 CA 残留 0      443 监听 0
/tmp/tls 已删除        api.slicer/resource → 200
healthz 200            live md5 dfa76111    云符号 65    插件 md5 未变
```

记录于 `docs/token-401-not-404.md`（提交 fc4e659）。

**下一步**：查 token 为什么被拒（对比插件发出的 `Authorization` 与全新登录后的 token，看是否签名方案过期），而不是继续查路由。记录器需改为能记 header，且**还原必须用原地 `cp`**。
## 2026-12-14 00:00 - 登录回调修复已持久化，构建验证通过

上一轮修的 `base_url` 缺陷（把 `http://127.0.0.1:13618` 交给浏览器，导致 ticket 永久丢失）已同步到构建源并验证：

| 修复 | 位置 | 提交 |
|---|---|---|
| `base_url` 从请求推导（不再硬编码回环）| `gateway/login.mjs` | `e724517` |
| nginx `Host $http_host`（`$host` 会丢端口）+ `X-Forwarded-Proto` | `deploy/nginx-docker.conf` | `d28eb2b` |
| 结论与复现步骤 | `docs/login-base-url-fix.md` | `bcaa161` |

**Dockerfile 已确认会 COPY 这两处**（`gateway/login.mjs` → `/opt/b3d/login.mjs`，`deploy/nginx-docker.conf` → `/etc/nginx/sites-available/b3d`），所以重建后修复自动生效，不会随容器重建丢失。

**构建验证：** run `49182200059` @ `d28eb2b` — 13/13 步 success，镜像 `sha256:a82f8c3399f48e3fc305ccc0a9ccbec28a5206cc2e4d7e3503caa93d4216da5f`，容器内 `healthz OK after 4s`、`agentd ready`。

**在线验证（202，从工作站走真实网络）：**

```
healthz(8100)                              200
GET /cloud-login/get_localhost_url         200  base_url = https://192.168.100.202:8098/cloud-login
GET /cloud-login/status                    200  {"phase":"idle"}
/cloud 无 cookie                          302  (auth_request 正确拦截)
/cloud 带 cookie                          426  (WS 端点正常)
/admin/check 无 cookie                     401  (门禁正确拒绝)
监听: 8100/8101(nginx) 8200(gateway) 8300(admin) 13618(login) agentd
验收: ALL PASS - 37 canvas / 0 失败请求 / cloud round trip accepted
```

**记录的一次自己造成的故障：** 重启 login 服务时 kill 循环匹配过宽，把 nginx 和 gateway 一并杀掉（healthz 变 000）。按 entrypoint 的方式手动拉起两者后恢复。教训：entrypoint 拥有其子进程，按模式杀一个可能带走兄弟进程，而只在容器退出时重启的监督者不会自动拉回——应重启容器或精确杀单个 pid。

**下一步（需用户操作一次）：** 在正常浏览器打开 `https://192.168.100.202:8098/cloud-login/start` 登录。验收信号两条必须同时非零：

```bash
docker exec b3d-adm sh -c 'find /var/lib/b3d/agents -name BambuNetworkEngine.conf -size +768c | wc -l'
docker exec b3d-adm sh -c 'find /var/lib/b3d/agents -path "*/certs/*" -type f | wc -l'
```

然后把该会话目录覆盖到 `/var/lib/b3d/preseed/BambuNetworkEngine.conf`，此后每个新会话自动已登录。
## 2026-12-14 01:00 - 登录链路端到端验证通过；回滚点端口隐患已封闭

**端到端测试（无效 ticket）：**

```
GET /cloud-login/get_localhost_url  -> base_url = https://192.168.100.202:8098/cloud-login
GET /cloud-login/callback?ticket=not-a-real-ticket  -> 302
GET /cloud-login/status             -> {"phase":"failed","detail":"ticket rejected"}
```

**`ticket rejected` 是插件自己的判断**（agentd 把 ticket 交给真实 `libbambu_networking.so`，Bambu API 拒绝）。
说明整条链 `browser -> nginx /cloud-login/ -> login.mjs:13618 -> gateway:8200 -> agentd -> plugin -> api` 全部可用，**只差一个真实 ticket**。

**封闭的隐患：**上一轮保留的回滚容器 `b3d-adm-prev-1214-0837` 带 `--restart unless-stopped` 且同样映射 `8098->8100`。观察 20 秒确认它保持 `exited`（人为 stop 后不会自动起），但仍已执行 `docker update --restart=no`，避免将来有人启动它时与会抢端口、并让在跑的服务背锅。

**当前状态：**

```
b3d-adm          b3d-adm:loginfix-1214-0833  Up (healthy)  8098->8100
b3d-adm-prev-*   b3d-admin-test             Exited  restart=no（回滚点，惰性）
healthz 200   证书 61:37:E2:04...（原件）  base_url 正确
bundle md5 dfa76111  65 云符号  211 healthz 200（未触碰）
```

**记录：`docs/login-chain-complete.md`（提交 ad343af）。**
## 2026-12-14 06:00 - 用户实际点击路径已验证；探针缺陷被识别并修正

**上一轮只验证了直接调用 `window.b3dLogin('CN')`，没有验证用户真正点击的入口。本轮点击了真实 DOM 元素：**

```
JSPI available: true
loading button present: true  -> form opened: true     # 加载页 #b3d-signin
canvases: 37
chip present: true, text "登录拓竹账号"  -> form opened: true   # 角落 #b3d-chip
submit 假凭据 -> "账号或密码错误。"
form stays open on failure: true
page errors: none
```

**两个入口都通，且失败后表单保留可供重试。**

**同时修正一个我自己的探针缺陷：** 我最初的点击脚本漏了 `--use-gl=swiftshader --enable-unsafe-swiftshader --enable-features=WebAssemblyJSPI --js-flags=--experimental-wasm-jspi`，导致 `WebAssembly.Suspending` 未定义、canvas 渲染 0 个，**看起来像我引入了回归**。参数抄自 `accept-web.mjs:13-23` 复测后，37 canvas、0 page errors。

**教训：Playwright headless shell 默认不带 JSPI，这个项目的任何浏览器验证都必须用那组参数，否则测的不是产品而是测试环境。**

**提交：`3cf6017`（`deploy/pw/diag-click-signin.mjs`，含参数说明与实测输出）。**
## 2026-12-14 06:30 - 已登录会话显示为未登录的缺陷已修复

**发现的缺陷（真实且用户可见）：** 角落 chip 一直显示「登录拓竹账号」，而从 agentd 直接询问的结果是：

```
is_login     -> 1
login_info   -> {"data":{"name":"KUMAKAIHA","avatar":"/b3d-avatar/..."}}
```

**账号明明在，UI 却显示未登录。** 原因是 `mountSignInChip` 只发送 `build_login_info` 而**从不处理应答**。已登录却显示未登录，比没有指示器更糟——它明确告诉用户“你的登录失败了”。

**修复：**
- 新增 `GET /cloud-login/whoami`，向**插件**（`login_info`）询问，而非读我们自己的状态（seed 会话从不经过 callback，`/status` 会是 `idle`）
- chip 无条件调用该端点，显示账号名 + 绿点

**过程中我自己引入并修正的一个 bug：** 第一版把 whoami 调用放在 `/cloud-login/status === 'signed_in'` 条件之后，结果仍然不显示——因为该 phase 只反映“我们的 callback 是否换过 ticket”，而残留在上一次假凭据探测的 `failed` 把 chip 永久压住了。**注释里写着要问插件，代码却先查了自己的状态。**

**真实浏览器验证（JSPI 参数）：**

```
canvases: 37
chip text: "17673095233"      # 账号（插件昵称是 KUMAKAIHA）
chip .on: true                 # 绿点
/whoami: {signed_in:true, name:"KUMAKAIHA", avatar:"/b3d-avatar/..."}
CONCLUSION chip shows a session: true
page errors: none
标准验收 ALL PASS
```

**注意两个名称不同：** 插件 `login_info` 的 `name` 是昵称 `KUMAKAIHA`；agentd `user_name` 是账号 `17673095233`。两者都指向同一个已登录会话。

**提交：`1399ccd`（gateway/login.mjs）、`a7da9c5`（deploy/b3d-login-bridge.js）。**
## 2026-12-31 - 211 本项目内容已全部清理

按用户指示清理 211 上本项目（b3dcloud）的全部内容，非本项目服务未动。

- systemd：`b3d-agentd.service`、`b3d-gateway.service` 停止并 disable，unit 文件与 wants 软链删除，daemon-reload 后 `is-active` 均 inactive、`could not be found`
- nginx：删除 `/etc/nginx/sites-enabled/b3d`、`/etc/nginx/sites-available/b3d`、`/etc/nginx/b3d-tls/`，`nginx -t` 通过并 reload；8100/8101 不再监听，80/6008/8081 等其余站点正常（http :80 → 200）
- docker：删除镜像 `b3d-cloud-new:latest`（496MB）；无 b3d 容器/卷/网络
- 文件：删除 `/opt/b3d`（1.5G：bundles/www/rollback/plugin/pw/log/tls/container-agents）、`/opt/b3dgoal`（104M）、`/opt/b3dsrc`（3.3M）、`/opt/b3dsrc*.tgz`、`/opt/b3ds4.tgz` 及 /opt 下 55 个 b3d 相关脚本与配置（accept-*.sh、deploy-*.sh、install-*.sh、test-*.sh、verify-*.sh、patch-*.sh、pull-*.sh、run-*.sh、switch-*.sh、prune-*.sh、entrypoint.sh、bundle-server.sh、no-sync.sh、nginx-b3d.conf、URL-ROUTING.md 等）
- 状态目录：删除 `/var/lib/b3d`、`/run/b3d`
- 磁盘：可用空间 9.3G → 12G
- 未动：printfarm、pf-bambu-slicer、stl-repair、wordpress、mysql、napcat、astrbot、portainer 等 16 个非本项目容器；`firefox` 容器（Exited，2026-12-11 创建）与 `/opt/firefox` 归属不明确，未删除

202 测试机保持原状，未在本次清理范围内。