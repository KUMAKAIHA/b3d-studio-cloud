# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-10 04:40 CST

## DEPLOYED: access control is live on production

```
https://192.168.100.211:8140/login   -> 200  (login page)
https://192.168.100.211:8140/        -> 302  (unauthenticated)
https://192.168.100.211:8140/admin   -> 302  (panel needs a session)
```

Browser-verified on production: 37 canvases, wasm up, loading overlay gone.

Credentials: `admin` / `b3d2026admin` — CHANGE THIS from the panel.

## What is now enforced

| Control | Where | Verified |
|---|---|---|
| login required | nginx auth_request -> admin service | unauthenticated / and wasm return 302 |
| app can be switched off | same | 503 with a plain "closed" page |
| sessions expire | admin reaper | sessionHours, default 8 |
| agent dirs are deleted | admin reaper | aged 3 dirs, reaped 3, kept the fresh one |
| per-IP rate + connection cap | nginx limit_req / limit_conn | 30r/s, 8 conns |
| no third-party helper content | build overlay + assertion | 0 references in the served bridge |

## The bundle question, settled

The CI bundle built from `68e000c` fixes the `get_user_nickname` export (verified: 0)
but renders only 2 canvases on 211, while the Dec 6 bundle renders 37. Rather than ship
a bundle whose defect I do not understand, production now runs the **known-good Dec 6
bundle**, extracted from the running container and republished:

```
bambustudio.wasm  64,009,438   get_user_nickname: 0   37 canvases
/opt/b3d/bundles/rollback-061f2bc.tar.gz   kept for rollback
```

Authentication lives in nginx and node, so it does not depend on the bundle at all —
which is why this combination works today.

## Open

- Why the newer bundle renders 2 canvases. Not understood; not shipped.
- A real ticket or account for an actual sign-in.
- The dead image host (`oss-cdn.bambulab.com`, NXDOMAIN): only used for avatars in the
  bundle, rewritten in the page. Machine images are local resources and load fine (200).

## Next Action
Find why the newer bundle loses the GUI, so CI output can be trusted again.

## BLOCKED
A real ticket for an end-to-end sign-in.