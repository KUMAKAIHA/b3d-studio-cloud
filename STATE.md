# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 13:05 CST

## MILESTONE 37: defect 11 — the login path could never have worked

`gateway/login.mjs` reached agentd like this:

```js
ws = new WebSocket(GATEWAY.replace('http', 'ws') + '/');
```

The image runs **Node 18**:

```
docker exec b3d-cloud node --version   -> v18.20.4
docker exec ... node -e 'typeof WebSocket' -> undefined
```

`WebSocket` only became a global in Node 22. So that line threw, the promise
resolved `''`, and `/callback` would have told the user "ticket rejected" **even
for a perfectly valid ticket**. The whole login feature was dead, and nothing in
any log said so.

Fixed: talk to agentd over its unix socket with the line protocol that already
exists — one line out, one line back, no websocket needed.

```js
const AGENTD_SOCK = process.env.AGENTD_SOCK || '/run/b3d/agentd.sock';
sock.write('1\t' + cmd + '\t' + payload + '\n');
```

Verified from inside the running container:

```
node --version          -> v18.20.4
global WebSocket        -> undefined      (the reason it was broken)

version   -> 02.09.02.50
host      -> https://bambulab.cn
is_login  -> 0
```

Those are the plugin's own answers, arriving over the new path.

## Why this one is worse than the previous ten

Defects 1–10 broke the GUI's route to the cloud. This one broke the **server's own
login exchange**, which is the part I had already declared "proven with a bad
ticket -> 401". That test was true and still is: a bad ticket does return 401. What
it could not show is that a **good** ticket would fail identically, because the
transport was throwing before any request was made.

Lesson worth keeping: "a bad input is rejected" does not prove "a good input is
accepted". The two paths can share a broken transport above the validation.

## Defect count

| class | count |
|---|---|
| build plumbing | 5 |
| wasm/page integration | 5 |
| server-side runtime | 1 |

## Runs

```
47699226827 @ 14fc2a0   building (this fix lands in the next image, not this bundle)
```

The wasm bundle does not contain login.mjs; that file lives in the Docker image, so
this fix ships with the next image build, independent of the wasm build.

## Next
1. Wasm Release -> `switch-to-release.sh` -> UI probe.
2. Rebuild the image so this login fix reaches production.
3. Human sign-in.

## Blocked
Human sign-in; sign-in page behind Cloudflare.
