# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 03:30 CST

## MILESTONE 87: a real click advanced the wizard into the login flow

Screenshotted, located the wizard iframe by content, clicked 开始 with a real CDP
mouse event, and re-screenshotted. The page changed:

| Before | After |
|---|---|
| 欢迎使用Bambu Studio + [开始] | **请选择登录区域** + [下一步] |
| — | 亚太 / 中国内地(大陆) / 欧洲 / 北美 / 其他 |

Frames measured before the click:

```
{"id":"1","x":0,  "y":67,"w":224, "h":888,"disp":"block","content":"no"}
{"id":"2","x":224,"y":67,"w":1440,"h":888,"disp":"block","content":"no"}
{"id":"9","x":422,"y":177,"w":820, "h":630,"disp":"block","content":"wizard"}
button: {"x":837,"y":611}
```

The earlier attempt clicked (112,511) inside the 224 px sidebar, which is why nothing
moved — a wrong target, not a dead UI. Locating the iframe by its text and computing
the button rect inside it gave the right coordinates.

### What this establishes

| Claim | Evidence |
|---|---|
| the UI responds to real mouse events | a CDP-dispatched click changed the view |
| the wxWebView dialog runs its own JS | it navigated to the next step |
| **the first step of the login flow exists and works** | the region picker is step one |

This is the strongest evidence so far that the app is a working native HTML
application rather than a rendered picture: a real input event produced a real state
change inside a nested webview.

### Still not claimed

The region picker was not driven further. Reaching the actual sign-in and receiving a
ticket needs a real account, which is the same blocker as before. What changed is that
the path up to that point is now demonstrated, not assumed.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done — interactive in a real browser |
| official source transpiled | done |
| official closed plugin (server) | done, 10 commands |
| multi-account isolation | done, deployed |
| low memory | done, 66 MiB idle |
| CI -> Docker image | done |
| mount-free delivery | done, rehearsed |
| login | wizard reaches the region step; ticket shape verified |
| **GUI drives the cloud path** | wasm run 47706049726 @ 97713d0 |

## Next
Bundle Release -> switch-to-release.sh -> accept-b3dcloud.sh must print READY.

## Blocked
A real account, to walk the region step into an actual sign-in.