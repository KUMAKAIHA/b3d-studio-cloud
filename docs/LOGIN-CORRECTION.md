# Correction: what the real login path is, and what my bridge actually does

> **Status note.** This file records an investigation; the current instructions are in
> `HOW-TO-SIGN-IN.md`. Where the two differ, that file is right — the in-app dialog is
> not reachable in this build (see `WHY-TICKET-CANNOT-REACH-APP.md`), and the working
> route is the callback server calling `agentd ticket_login`.


This file exists because I described the login flow wrong for several rounds. The
implementation still works, but the *story* was wrong and would have misled
anyone reading it.

## What I claimed

```
app opens <host>/sign-in in a webview
Bambu's page asks:  {command:"get_localhost_url"}
app answers:        {response:{base_url:"http://127.0.0.1:13618"}}
Bambu redirects to  /callback?ticket=...
```

I then implemented that, and "verified" it by curling
`/cloud-login/get_localhost_url` myself and getting a sensible answer.

## What the code actually does

`get_localhost_url` **does not exist anywhere in BambuStudio's source**. Grep:

```
grep -rn 'get_localhost_url' bambu/resources/web/ browser-port/shared/
-> (no matches)
```

So that handshake never happens. My "verification" proved only that *my own*
endpoint answers *my own* request — a closed loop with no external truth in it.

The real path (`WebUserLoginDialog.cpp`):

```cpp
TargetUrl = agent->get_bambulab_host() + "/sign-in";
m_browser = WebView::CreateWebView(this, TargetUrl);   // a real embedded webview
...
// scripts from the page arrive as webview script messages:
if (strCmd == "user_login" || strCmd == "user_ticket_login")
    wxGetApp().handle_script_message(j.dump());
```

and `GUI_App::handle_script_message` calls `m_agent->change_user(...)`. Every page
under `resources/web/` defines its own `HandleStudio(pVal)` to receive those
messages. Each webview frame replaces `window.postMessage` — the shared bridge's own
comment says so: "pages replace window.postMessage (Orca's Home:
window.postMessage = HandleStudio)".

## What this means for the deployment

1. **The login popup is the official one.** `ZUserLogin` is instantiated at
   `GUI_App.cpp:4827`, so the wx build opens its own webview to Bambu's sign-in.
   My bridge is not required for that path to exist.
2. **My `HandleStudio` on the main page is a fallback, not the mechanism.** It
   answers commands the app posts, which is why it removed the
   `HandleStudio is not defined` errors — but it lives on the main page, while the
   real conversation happens inside a webview frame that has its own handler.
3. **The server-side ticket exchange is genuine.** Whatever produces a ticket —
   official webview or the manual `b3dCloudLogin(ticket)` path — the exchange
   `get_my_token -> get_my_profile -> change_user` runs in agentd against the real
   plugin. That part is measured, and the Node-18 transport fix was real.

## The lesson

A test that calls my own endpoint and checks my own answer is not evidence about
the system. It is evidence about my endpoint. To test the real path I must drive
the real UI, or at minimum grep the source for the command I am claiming exists.

That grep is cheap and I did not run it. Three rounds of "login verified" rested
on it.

## What is still true

| Claim | Status |
|---|---|
| agentd runs the real plugin and answers | measured (10 commands) |
| ticket -> token -> change_user works in agentd | measured with a bad ticket (rejected by the plugin) |
| Node 18 had no WebSocket, so the exchange never ran | measured and fixed |
| official webview login exists in the wx build | confirmed at GUI_App.cpp:4827 |
| my get_localhost_url handshake participates | **no — it was self-testing** |
