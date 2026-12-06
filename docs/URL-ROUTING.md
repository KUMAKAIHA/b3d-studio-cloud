# Why the URL proxy cannot work from the browser alone

The cloud API host is **compiled into the wasm binary**:

```
$ grep -ao 'https://api\.bambulab[a-z.]*' bambustudio.wasm | sort -u
https://api.bambulab.cn
https://api.bambulab.com
```

It is a string literal in `.rodata`, built by `GUI_App::get_http_url()`. There is no
runtime setting, no config key, and no exported symbol to change it. The page
therefore issues `fetch("https://api.bambulab.cn/...", {mode:'no-cors'})` and the
browser either sends it cross-origin (no CORS header from Bambu -> opaque failure)
or blocks it.

## What does work

Route the traffic where it is emitted: **inside the browser or in front of it**,
not by editing the wasm.

### Option A - a server-side proxy and a hosts override (no rebuild)
Put the API host on the serving machine's `/etc/hosts` pointing at a local
reverse proxy that speaks TLS for that name. Every client that resolves through
that DNS then talks to us instead of Bambu. Requires the client to trust our CA.

### Option B - patch the string in the wasm (rebuild-free but binary surgery)
The host name is a fixed-length ASCII string in `.rodata`. Replace
`api.bambulab.cn` with a same-or-different-length host under our control and fix
the length prefix if it changes. This is exactly the kind of edit that breaks
silently on the next upstream build, so it should only ever be done by the
automated pipeline, never by hand.

### Option C - do the cloud calls on the server (recommended)
This is what `agentd` already is. The browser never needs to reach Bambu at all:
it forwards intent to agentd, agentd uses the real closed-source plugin over
native TLS, and the plugin streams results back. The URL string in the wasm
becomes irrelevant because the code path that uses it is no longer taken.

**Option C is the design.** Options A and B are workarounds for the preset sync
only, and the sync is a convenience, not a requirement.

## Measured facts behind this note

| Probe | Result |
|---|---|
| `curl -H 'Origin: https://192.168.100.211:8100' api.bambulab.cn/...` | `200`, **no** `access-control-allow-origin` |
| same request through our nginx `^~ /bambu-api/` | `200`, `287 bytes`, real JSON |
| plugin CDN reachable from 211 | `public-cdn.bblmw.com` -> `200` |
| wasm exports usable for URL override | none found |
