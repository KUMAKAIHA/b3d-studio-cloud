# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 15:50 CST

## MILESTONE 48: login failures are now visible to the user

Every failure path in the bridge only did `console.log`. Console output is invisible
to anyone who is not debugging, and **a login that silently does nothing looks like
a broken app** — the user cannot tell "Cloudflare challenged me" from "this thing
was never wired up".

Added a dismissible banner:

| Situation | What the user sees |
|---|---|
| popup blocked | 登录窗口被浏览器拦截了，请允许本页面弹出窗口后重试。 |
| popup opened | 已打开拓竹登录页。若出现"正在进行安全验证"，请稍候或刷新该窗口。 |
| plugin rejected | 登录未完成：<reason>。请重试，或在拓竹官网确认账号状态。 |
| success | 已登录拓竹云。 |

The "正在进行安全验证" line matters specifically: Cloudflare fronts
`bambulab.cn/sign-in`, so a user who lands on the challenge page needs to know that
is expected rather than a fault of this deployment.

Verified live after deploying the rebuilt image:

```
served bridge contains notices
  b3d-notice refs: 2
  has Chinese popup msg: 1
  has Chinese success msg: 1

app health:  / 200   /bambustudio.wasm 200   /cloud-login/status 200   /healthz 200
404 fix:     /nothing-xyz 404
```

## Two pipelines, used deliberately

The wasm build takes ~50 min; the image takes ~1 min. The bridge lives in the
image, so this change shipped in a minute **without touching the in-flight wasm
build** — which is still compiling the bundle that carries `B3DCloud`.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done |
| official source transpiled | done |
| official closed plugin (server) | done, 10 commands |
| multi-account isolation | done |
| low memory | done |
| CI -> Docker image | done |
| mount-free delivery | done |
| login transport + state + feedback | done |
| app pages + webview infrastructure | done |
| GUI drives the cloud path | waiting on wasm run 47701277429 |

## Next
Release -> `switch-to-release.sh` -> re-run the `cdp-wvinfra` probe and watch
`hasB3DCloud` flip from `undefined` to `"function"`.

## Blocked
Human sign-in; sign-in page behind Cloudflare.
