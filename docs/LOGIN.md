# Cloud login: the full path, and where it can stall outside our control

> **Status note.** This file records an investigation; the current instructions are in
> `HOW-TO-SIGN-IN.md`. Where the two differ, that file is right — the in-app dialog is
> not reachable in this build (see `WHY-TICKET-CANNOT-REACH-APP.md`), and the working
> route is the callback server calling `agentd ticket_login`.


## The flow, as implemented

```
user clicks "log in"
  -> b3d-login-bridge.js opens https://bambulab.cn/sign-in in a popup
  -> Bambu's page asks the host for a callback:  {command:"get_localhost_url"}
  -> bridge answers {response:{base_url:"https://<host>/cloud-login"}}
  -> user signs in on Bambu's own page (real CA cert, real credentials)
  -> Bambu redirects to  /cloud-login/callback?ticket=...&redirect_url=...
  -> gateway/login.mjs hands the ticket to agentd
  -> agentd calls the REAL plugin:  get_my_token -> get_my_profile -> change_user
  -> the plugin's session lives in its own forked process; the tab stores nothing
```

Verified end to end with a deliberately invalid ticket:

```
GET /cloud-login/get_localhost_url
  -> {"response":{"base_url":"http://127.0.0.1:13618"}}

GET /cloud-login/callback?ticket=not-a-real-ticket
  -> HTTP 401

GET /cloud-login/status
  -> {"phase":"failed","detail":"ticket rejected"}
```

"ticket rejected" is the plugin's own verdict, not a stub's. Everything on our
side of the exchange works.

## The one external risk: Cloudflare on Bambu's sign-in page

Measured from a headless Chrome against both paths:

```
https://bambulab.cn/sign-in      -> 403, then a Cloudflare challenge page
https://bambulab.cn/zh/sign-in   -> 403, then a Cloudflare challenge page

title:   请稍候…
body:    正在进行安全验证 / 本网站使用安全服务防护恶意自动程序
```

This is Cloudflare's bot check, not a fault in this deployment. A normal desktop
browser usually passes it automatically; a headless or unusual client may be held
on the challenge.

### What that means practically

| Situation | Outcome |
|---|---|
| you open the popup in your normal browser | challenge passes silently, login proceeds |
| the popup is blocked or challenged | login cannot complete; nothing else breaks |
| some browsers in restricted networks | challenge may loop |

### Options if the challenge becomes a problem

1. **Use the desktop app's flow shape.** Launch the sign-in URL in the user's
   real browser (not an embedded webview) and let it redirect back to
   `/cloud-login/callback`. Already what the bridge does with `window.open`.
2. **Log in with the official BambuStudio once**, then reuse its session
   directory as the agent's config dir. The plugin persists its session there, so
   agentd starts already signed in. This needs no browser interaction at all.
3. **Paste a ticket manually** via `b3dCloudLogin(ticket)`, which already exists
   and is tested.

Option 2 is the most robust for a headless server and is worth doing regardless:
it makes sign-in a one-time setup step rather than a per-session browser dance.

## What is NOT stored where

| Data | Location |
|---|---|
| Bambu password | never seen by us; entered on bambulab.cn |
| access/refresh token | inside the agentd child's config dir, encrypted by the plugin |
| browser storage | nothing auth-related |
| server-wide credential store | does not exist |

Each session's token lives in its own forked process. There is no table of
accounts to leak, because there is no account system — the Bambu account is the
identity.
