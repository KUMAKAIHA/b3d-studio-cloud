# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 17:40 CST

## MILESTONE 129: the first call after a page load returned an empty string

Two tabs, both loaded, both queried immediately:

```
before the fix
  tab A -> {"ver":"",  "login":false,"host":"https://bambulab.cn"}
  tab B -> {"ver":"",  "login":false,"host":"https://bambulab.cn"}
```

`host` came back but `ver` did not — because `host` was asked a moment later. The
cause was one line in `call()`:

```js
if (!s || !open) return new Promise(r => setTimeout(() => r(""), 50));
```

**When the socket was not open yet, the call resolved with `""` after 50 ms.** So the
first thing a page asked for after loading always looked like an empty answer, and an
empty answer is indistinguishable from a plugin that cannot answer.

### Fix

Wait for the connection, up to the caller's timeout, then give up:

```js
if (!s || !open) {
    return new Promise(function (res) {
        var waited = 0;
        var iv = setInterval(function () {
            waited += 100;
            if (open && ws && ws.readyState === 1) { clearInterval(iv); res(call(cmd, payload, timeout)); return; }
            if (waited >= (timeout || 30000)) { clearInterval(iv); res(""); }
        }, 100);
    });
}
```

### After deploying it

```
  tab A -> {"ver":"02.09.02.50","login":false,"host":"https://bambulab.cn"}
  tab B -> {"ver":"02.09.02.50","login":false,"host":"https://bambulab.cn"}
```

Both tabs, same two URLs, the empty strings are gone. A before/after pair on the same
probe is the only kind of evidence that actually closes a defect.

## Also measured this round: two tabs really are two sessions

```
agentd children with two tabs open   3
session dirs                         s000074 / s000075 / s000076
gateway log                          no errors
```

Each tab took its own directory, and each has its own child process. That is the
multi-account isolation claim, observed rather than asserted.

## Defect count: 39

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable |
| official source transpiled | done |
| official closed plugin (server) | done |
| multi-account isolation | measured: separate dirs and processes |
| low memory | 64.4 MiB idle |
| CI -> Docker image | green |
| first-call empty answer | fixed and verified before/after |
| CI -> wasm bundle | run 47714180209 in progress |
| login | ticket path verified end to end with a bad ticket |
| **GUI drives the cloud path** | waiting on the bundle |

## Next Action
Wait for the wasm run. Then switch-to-release and accept-b3dcloud.

## BLOCKED
A real ticket or a real account for a full sign-in.