# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 05:15 CST

## MILESTONE 92: the wizard completes, and the console confirms the app wants the cloud

Drove the whole first-run flow to the end: 开始 → 中国内地(大陆) → 下一步 → 同意 → 下一步.
The dialog closed and the app returned to the main window (sidebar: 模型库 / 近期打开文件 /
使用引导). Six clicks, every one landing where expected.

### The console told me what the app is trying to do

```
[GUI_App.cpp:7013] report consent failed http_code=0 error=Couldn't connect to server
[WebViewDialog.cpp:1008] get academy list error, status: 0, err: Couldn't connect to server
```

The app **actively tries to reach Bambu Cloud** for consent reporting and the academy
list, and fails because the deployed bundle is the stock stub — no cloud functions, so
no server connection. That is exactly the gap the in-flight build closes, and it is now
observed from the app side rather than inferred from symbol counts.

### Two harmless warnings, judged rather than chased

| Warning | Verdict |
|---|---|
| `SetContainingSizer(): Adding a window already in a sizer` | a wx layout assertion in the oxw port; the dialog still rendered and advanced correctly |
| `EnumerateFacenames is not implemented` | font enumeration stub in the wasm port; text renders (the screenshots prove it) |

Neither blocks the flow: the wizard completed and the UI is legible in the captures.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done — first-run flow completed by real clicks |
| official source transpiled | done |
| official closed plugin (server) | done, 10 core commands |
| multi-account isolation | done, deployed |
| low memory | done, 66 MiB idle |
| CI -> Docker image | done |
| mount-free delivery | done, rehearsed |
| slice engine | present; not yet exercised |
| login / cloud from the app | **app asks for it and fails on the stock stub — precisely the open item** |

## Next Action
Wasm Release -> `switch-to-release.sh` -> `accept-b3dcloud.sh` must print READY.

## BLOCKED
Real account sign-in (needs an account, not a technical step).