# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 10:45 CST

## MILESTONE 28: the external login risk, measured

### Bambu's sign-in page sits behind Cloudflare

Real Chrome against both paths:

```
https://bambulab.cn/sign-in     -> 403 then a Cloudflare challenge
https://bambulab.cn/zh/sign-in  -> 403 then a Cloudflare challenge

title:  请稍候…
body:   正在进行安全验证 / 本网站使用安全服务防护恶意自动程序
        Ray ID: a65e1079...
```

Not a fault in this deployment — it is Cloudflare's bot check on Bambu's own site.
A normal desktop browser usually clears it without interaction; headless clients
tend to be held.

**Consequence stated plainly:** the one step I cannot complete for you is a human
sign-in, and that page may itself challenge you. Everything before and after it
is proven.

Three ways forward are documented in `docs/LOGIN.md`; the most robust for a
headless server is to log in once with the desktop app and reuse its session
directory as the agent's config dir, which removes the browser from the loop
entirely.

### Our side of the exchange is verified

```
GET /cloud-login/get_localhost_url  -> {"response":{"base_url":...}}
GET /cloud-login/callback?ticket=x  -> 401
GET /cloud-login/status             -> {"phase":"failed","detail":"ticket rejected"}
```

"ticket rejected" is the plugin's verdict. The plumbing works.

## Disk brought back under control

```
before  41G used / 13G free / 77%
removed superseded build dirs   -10 MB
dangling images                 -139 MB
unused volumes                  -453 MB
after   40G used / 13G free / 76%
```

Deployment untouched and re-verified:

```
b3d-cloud  Up (healthy)  ghcr.io/kumakaiha/b3d-studio-cloud:latest
healthz=200   wasm=200   login=200
source tree kept: agentd b3dsrc.tgz plugin-assets third_party
```

## The build that matters

```
47698062110 @ f3d68b9
  Overlay our wasm patches  success   (first time ever)
  Build                     in progress
```

## Next
Build -> Package -> Publish Release -> `switch-to-release.sh`:
acceptance must print **READY (4 checks passed)**, then the new container boots on
8142, is verified, and only then replaces production.

## Blocked
Human sign-in (and its Cloudflare challenge).
