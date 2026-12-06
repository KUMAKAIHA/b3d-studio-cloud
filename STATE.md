# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 15:00 CST

## MILESTONE 121: the full page→gateway→agentd round trip, driven by hand

The acceptance script greps for "`/cloud`" in the JS. That proves a string exists, not
that the endpoint works. So I spoke websocket to it the way the page does:

```
upgraded: True
event frame bytes: 89
sent version request
total bytes: 122
has 02.09.02.: True
has reply type: True
snippet: {"type":"event","name":"ready","payload":"02.09.02.50"}
         {"type":"reply","id":"7","status":"ok","payload":"02.09.02.50"}
```

Three things confirmed at once:

| Step | Result |
|---|---|
| TLS + websocket upgrade on /cloud | `101 Switching Protocols` |
| the gateway announces readiness | `event: ready` with the plugin version |
| a request gets a correlated reply | `reply id=7 status=ok payload=02.09.02.50` |

That is the **entire transport** the page-side `B3DCloud` will use, exercised by an
independent client. The only part missing from this picture is the page itself.

### A mistake on the way to it

The first attempt sent the command immediately after the upgrade and read once — it got
89 bytes, the `connected` event, and no reply. That looked like a broken request path.
It was my read ordering: the event arrives first, and reading a single frame consumed
it. Draining the event, then sending, then reading with a deadline, gave the reply.

Worth recording because "no reply" and "I read the wrong frame" look identical from
one recv.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable |
| official source transpiled | done |
| official closed plugin (server) | done |
| multi-account isolation | done |
| low memory | 64.4 MiB idle |
| CI -> Docker image | green |
| **page→gateway→agentd transport** | **verified by an independent client** |
| CI -> wasm bundle | Build ~64 min of ~360 |
| login | flow reaches the printer step |
| **GUI drives the cloud path** | page side still needs the patched bundle |

## Next Action
Watch the build; when it lands, run accept-b3dcloud.sh and expect CHECK 1-3 to pass.

## BLOCKED
Real account sign-in; one human file-pick for slicing.