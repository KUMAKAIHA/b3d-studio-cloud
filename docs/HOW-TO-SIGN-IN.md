# How to get this deployment signed in

The in-app login dialog cannot work — see `LOGIN-LIMIT.md`. Three paths, in order
of practicality. **A is recommended.**

## A. Reuse a desktop session (recommended, no browser on the server)

1. On any machine with a GUI, install BambuStudio and sign in normally.
2. Copy its config directory:
   - Linux: `~/.config/BambuStudio`
   - macOS: `~/Library/Application Support/BambuStudio`
   - Windows: `%APPDATA%\BambuStudio`
3. Put it on the server:
   ```sh
   scp -r BambuStudio root@192.168.100.211:/opt/b3d/container-agents/preseed
   ```
4. Use it as a session's config dir. Either copy it over an existing session:
   ```sh
   docker exec b3d-cloud sh -c 'cp -a /var/lib/b3d/preseed/. /var/lib/b3d/agents/s000001/'
   ```
   or start agentd with it. The session then begins logged in.

The plugin keeps the token in that directory, encrypted; nothing here hands a
token to the browser.

## B. Ticket hand-off through this server's callback

Already implemented (`b3dLogin()` in the login bridge): a real browser tab opens
Bambu's sign-in, and our origin receives `/cloud-login/callback?ticket=...`.

**Unverified**: whether Bambu's sign-in page will redirect to an arbitrary target.
That needs a real account. If it works, this is the nicest UX. If it does not, it
fails visibly now (the bridge shows a banner), not silently.

## C. Paste a ticket

```js
b3dCloudLogin("<ticket>")
```

Tested path; the ticket goes straight to agentd and the plugin does the exchange.

## What each path touches

| Path | Browser needed | Verified |
|---|---|---|
| A | no | mechanics yes, a real signed-in dir is needed to confirm end to end |
| B | yes | server side yes; redirect behaviour unknown |
| C | to obtain the ticket | yes |

## Why not just "fix" the in-app dialog

The webview port refuses to embed cross-origin pages and opens them in a
`noopener` tab. The cross-origin isolation that makes the app's threads work is
the same thing that forbids the embed. There is no setting to flip; it is the
consequence of the design that makes the whole port possible.
