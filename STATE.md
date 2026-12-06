# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 03:05 CST

## MILESTONE 86: the UI is a real native HTML app, and the wizard proves the resources work

Captured a full page from production in real Chrome. What is on screen:

```
menubar      文件  ↻ 校准
tabs         准备 | 预览 | 设备
sidebar      模型库 / 最近打开文件 / 使用引导
dialog       配置向导 — 欢迎使用Bambu Studio
             Bambu Studio需要几步安装步骤，让我们开始吧！   [开始]
```

No VNC, no image stream: these are DOM elements and canvas widgets the browser
paints itself.

### The measurement that explains the earlier IFRAME

```json
{"canvases":37, "wxRunning":true, "windowDivs":["window-2".."window-11"],
 "centreElement":"IFRAME", "textLen":0}
```

`centreElement: IFRAME` looked suspicious until the screenshot: **that iframe is the
first-run wizard**, which is a wxWebView. **It renders** — which means the
`resources/` web pages are being served correctly. That is the same path the Device
tab uses, so the resource work from milestones 42–45 is visibly paying off.

`textLen: 0` is also expected: the app draws its labels into canvas, so there is no
DOM text to read. A screenshot is the only way to see it.

### What this proves, and what it does not

| Claim | Evidence |
|---|---|
| native HTML UI, not streaming | DOM canvases + iframe, screenshotted |
| Chinese localisation intact | menu and dialog text in the capture |
| the wxWebView dialog renders from resources | the wizard is visible |
| clicks reach the app | **not proven** — no synthetic click was tried |

The last line is the honest gap. The UI *looks* complete; whether a click on 开始
advances the wizard is a separate test that needs the app to be driven, and it is
the natural next check.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done — full UI captured in a browser |
| official source transpiled | done |
| official closed plugin (server) | done, 10 commands |
| multi-account isolation | done, deployed |
| low memory | done, 66 MiB idle |
| CI -> Docker image | done |
| mount-free delivery | done, rehearsed |
| app pages | 13/13 serve; the wizard renders through that path |
| login | ticket message shape verified |
| **GUI drives the cloud path** | wasm run 47706049726 @ 97713d0 |

## Next
1. Drive a click (开始) to confirm interactivity, not just rendering.
2. Bundle Release -> switch-to-release.sh -> accept-b3dcloud.sh must print READY.

## Blocked
A real ticket or a signed-in desktop config directory.