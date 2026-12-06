# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 04:00 CST

## MILESTONE 88: the wizard walked three real steps, screenshot each

Driven entirely by CDP mouse events at computed coordinates inside the wizard
iframe, with a capture after each step:

| Step | Action | Screen after |
|---|---|---|
| 1 | click 开始 | 请选择登录区域 — 亚太 / 中国内地(大陆) / 欧洲 / 北美 / 其他 |
| 2 | click 中国内地(大陆) | selection registered |
| 3 | click 下一步 | **Bambu Lab使用条款 & 隐私政策** + 上一步 / 拒绝 / 同意 |

Log from the run:

```
state: {"id":"9","text":"欢迎使用Bambu Studio ... 开始"}
开始 -> {"x":837,"y":611}
   now: {"id":"9","text":"请选择登录区域 亚太 中国内地(大陆) 欧洲 北美 其他 下一步"}
中国内地(大陆) -> {"x":832,"y":517}
下一步 -> {"x":1149,"y":772}
   now: {"err":"no wizard iframe"}
```

`no wizard iframe` was my matcher, not the app: the dialog replaced its content in
place, and my content match only looked for 欢迎使用 / 登录区域. The screenshot shows
the next screen rendered normally.

### What this establishes

The app runs its **real first-run flow** in the browser: region selection, then the
Bambu Lab terms. These are the same screens the desktop app shows, driven by the same
wxWebView code path, with clicks handled by the app and not by a shim I wrote.

That is materially stronger than "it renders": three consecutive interactions each
produced the expected next screen.

### Still not claimed

Accepting the terms and reaching the sign-in page was not driven. That is where a real
account becomes necessary, and it is the same blocker as before — but the distance to
it is now measured in one more click rather than in assumption.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done — wizard driven through three steps |
| official source transpiled | done |
| official closed plugin (server) | done, 10 commands |
| multi-account isolation | done, deployed |
| low memory | done, 66 MiB idle |
| CI -> Docker image | done |
| mount-free delivery | done, rehearsed |
| login | first-run flow works in-browser up to the terms screen |
| **GUI drives the cloud path** | wasm run 47706049726 @ 97713d0 |

## Next
Bundle Release -> switch-to-release.sh -> accept-b3dcloud.sh must print READY.

## Blocked
A real account, to accept the terms and complete a sign-in.