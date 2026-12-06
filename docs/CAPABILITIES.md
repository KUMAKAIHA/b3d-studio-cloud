# What this deployment does, does not do, and cannot do

Written after measuring each line. Anything not measured is marked as such.

## Works, verified in a real browser

| Capability | Evidence |
|---|---|
| The app runs as a native HTML page | 37 canvases, DOM UI in a screenshot, no stream |
| Chinese UI throughout | menu, wizard and dialogs captured in Chinese |
| First-run flow completes | six real clicks: 开始 → 区域 → 条款 → 打印机 → 下一步 |
| The app is interactive | a CDP mouse event advanced the wizard |
| wxWebView dialogs render | the wizard itself is one |
| The slicing engine is present | slic3r/GCode/PrintConfig/TriangleMesh strings in the 64 MB module |
| The official plugin runs server-side | 10 commands answer with the plugin own values |
| Login state is per-user | four concurrent sessions, four processes, four config dirs |
| Memory stays low | 66 MiB idle; a passive visitor costs nothing; 12 connections left no leak |
| It survives a restart | container restart → healthy in 2 s, pages and alias restored |

## Works, one human click needed

| Step | Why it needs a person |
|---|---|
| Loading a model | the wasm file open uses the browser native picker |
| Signing in | needs a real Bambu account |

A 20 mm cube is served at `/testmodel/cube20.stl` so the model step is one download
plus one pick.

## Cannot work in this build

**The in-app sign-in dialog cannot complete.** The webview port refuses to embed a
cross-origin page and opens it in a `noopener` tab, so a ticket can never come back
to the app. Three alternatives are in `HOW-TO-SIGN-IN.md`; the recommended one reuses
a desktop sign-in directory via `B3D_AGENT_SEED`.

## Does not survive

**A page reload loses the loaded project.** The module ships MEMFS only (47 references,
zero indexedDB), so models and unsaved edits live in the tab. Export before closing.
The cloud session survives, because it lives in the agentd process, not the tab.

## Deliberately out of scope

Twelve cloud functions are unimplemented and log `can not find function`: model-mall
ratings, HMS snapshots, AMS filament sync, device-region reporting and similar. The
app degrades cleanly (null pointer plus a warning, no crash), and none of them sits on
the login or print path.

Third-party printer covers (Qidi, Prusa) 404 inside the app catalogue. This instance
talks to Bambu printers; every Bambu image serves 200.

## Still unverified

| Question | Why |
|---|---|
| does a wrapper call reach a real signed-in account end to end | needs an account |
| does a slice produce G-code | needs a model picked by a person |
| can Bambu redirect a ticket to our callback | needs a real sign-in to test |

## The honest summary

The application, the official plugin, the isolation and the delivery are all measured.
The two things left are both marked by needing a human, not by being unfinished: pick a
file, and sign in. Everything that could be tested without an account has been.