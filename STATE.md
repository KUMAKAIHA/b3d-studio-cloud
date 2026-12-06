# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 00:10 CST

## MILESTONE 78: defect 25 — the ticket path bypassed the official exchange

`b3dCloudLogin(ticket)` used to do this:

```js
call("ticket_login", ticket).then(r => {          // ask agentd directly
    window.postMessage({ command: "studio_userlogin", ... }, "*");   // then fake it
});
```

Two problems, and the second is the serious one:

1. It skipped the app own `TicketLoginTask`, which is the code that talks to the
   closed plugin and calls `m_agent->change_user()`.
2. It **manufactured a `studio_userlogin` message** whether or not the app had
   actually logged in, so the UI would show a signed-in state on the strength of my
   own assertion rather than the plugin answer.

That is the "private scheme" I was told not to invent, wearing a different hat.

### Now

```js
window.postMessage({
  command: "user_ticket_login",
  sequence_id: "10001",
  data: { ticket: String(ticket) }
}, "*");
```

which is exactly what `GUI_App.cpp:6026` expects. The app runs its own
`TicketLoginTask`, the closed plugin performs the exchange, and `change_user` is
called by the app. The bridge then **asks** `b3dCloudStatus()` and reports what the
plugin says — it no longer asserts the outcome.

JS syntax checked; the changed file lives in the image, so a rebuild will carry it.

## Defect count: 25

| class | count |
|---|---|
| build plumbing | 5 |
| wasm/page integration | 10 |
| server runtime | 5 |
| static serving | 2 |
| release gate | 1 |
| resource accounting | 1 |
| pre-js robustness | 1 |

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done |
| official source transpiled | done |
| official closed plugin (server) | done, 10 commands |
| multi-account isolation | done, deployed and verified |
| low memory | done, 66 MiB idle |
| CI -> Docker image | done, auto-built |
| mount-free delivery | done, rehearsed |
| login | ticket now goes through the official exchange |
| **GUI drives the cloud path** | run 47704074837 @ df2811b |

## Next
Wasm Release -> switch-to-release.sh -> accept-b3dcloud.sh must print READY.

## Blocked
A real ticket or a signed-in desktop config directory.