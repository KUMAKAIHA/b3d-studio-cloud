# The hard limit: this build cannot show Bambu's sign-in page inside the app

> **Status note.** This file records an investigation; the current instructions are in
> `HOW-TO-SIGN-IN.md`. Where the two differ, that file is right — the in-app dialog is
> not reachable in this build (see `WHY-TICKET-CANNOT-REACH-APP.md`), and the working
> route is the callback server calling `agentd ticket_login`.


Found by reading the webview backend's own header comment, not by guessing.

## What the port says

`owx/src/wasm/webview_wasm.cpp`, lines 27–33:

```
A web view shows the program's own pages only: a page of another site
(http/https outside the page's origin) opens in a new browser tab instead,
whether the program asks for it (LoadURL) or the page does
(a link, location = ..., window.open, a form). The frame stays on the page it had.
A desktop web view would show that site inside the program; in a browser tab it
would be a site inside our site (sign-in pages included), and the page's
cross-origin isolation refuses most of them anyway. The new tab cannot reach back
(noopener).
```

## What that means for login

`ZUserLogin` calls `WebView::CreateWebView(this, "https://bambulab.cn/sign-in")`. In
a browser that is a **cross-origin URL**, so:

1. The embedded webview stays on about:blank — the sign-in page is **not** shown in
   the dialog.
2. A new tab opens with the real Bambu sign-in page.
3. That tab has `noopener`, so it **cannot call back** into the app. No ticket ever
   arrives through `handle_script_message`.

So the desktop login flow cannot work as-is. This is not a defect in this
project — it is why the app's page is cross-origin isolated at all (the isolation
that makes the §threads work is exactly what forbids embedding a foreign site).

## What actually works, in order of practicality

### A. Sign in with the desktop app once, reuse its session

The plugin stores its session in a config directory. Point agentd's config at a
directory produced by a real BambuStudio login and the agent starts signed in — no
browser involved.

```sh
# On a desktop machine with BambuStudio signed in:
#   ~/.config/BambuStudio/   (or %APPDATA%/BambuStudio)
# Copy that directory to the server and use it as the agent's config dir:
docker run ... -v /path/to/that/dir:/var/lib/b3d/agents/s000001 ...
```

This is the most robust option for a headless host and needs no code from us.

### B. Ticket hand-off through our own callback (already built)

Open Bambu's sign-in in the **user's** browser with a redirect back to this server:

```
https://<host>:8140/cloud-login/start   -> redirects to bambulab.cn/sign-in?redirect=<ours>
Bambu redirects to  /cloud-login/callback?ticket=...
login.mjs -> agentd ticket_login -> plugin
```

This is exactly what `b3d-login-bridge.js`'s `b3dLogin()` does today with
`window.open`; it works because the popup is a real browser tab, not an embedded
frame, and our own origin receives the callback.

The catch is whether Bambu's sign-in page will honour an arbitrary redirect target.
That is unverified — the flow needs a real account to test.

### C. Manually paste a ticket

`b3dCloudLogin(ticket)` exists and is tested. Whoever obtains a ticket can feed it
in.

## What is proven, and what is not

| Claim | Status |
|---|---|
| the plugin's ticket exchange works server-side | measured (bad ticket -> plugin's own rejection) |
| the server can receive a ticket and act on it | measured |
| the auth UI renders inside the app | **impossible in this build** (noopener, cross-origin) |
| a real browser tab can hand a ticket back | **unverified** — needs a real account |

## Recommendation

Use **A** for the deployed service: it is a one-time setup, needs no browser
interaction, and matches how the plugin already persists sessions. Keep **B** and
**C** as fallbacks.

I am not going to claim the in-app login dialog works. The port's own comment says
it cannot, and pretending otherwise would waste your time on a button that opens an
empty frame.
