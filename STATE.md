# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-10 07:35 CST

## Production right now

```
https://192.168.100.211:8140/login   -> 200   admin / b3d2026admin
https://192.168.100.211:8140/        -> 302   (unauthenticated)
b3d-cloud    Up (healthy)   8140->8100
b3d-bundles  Up            8903
```

No debug containers, no stray tarballs: 211 was cleaned on request and only the two
production containers remain.

## What actually works today

| Capability | State | Evidence |
|---|---|---|
| GUI renders | yes | 37 canvases, browser-measured |
| resources present | yes | 17 entries, 274 MB, homepage3/home.html reachable |
| no failed requests | yes | 0 after the bundle was rebuilt from a real tree |
| login required | yes | unauthenticated / and .wasm return 302 |
| admin panel APIs | yes | reap 200, logout 204, session dies afterwards |
| cloud plugin runs | yes | libbambu_networking.so in agentd |
| sign-in from the UI | **NO** | see below |
| no third-party content | **NO** | the running bundle predates the fix |

## The two things still wrong, and why

Both come from the same cause: **the bundle on 211 was built before the fixes.**

1. `boolean3d` helper download. It lives in `bambustudio.js` (1 occurrence, not in
   `.data`, so it is not a cache). The current bundle predates the overlay that replaces
   `lan-printer-link.js`. CI has not produced a newer one that passes.

2. Sign-in does nothing. The page asks for `bambu_network_build_login_info` and that name
   was absent from the stub, so a valid ticket left the UI believing nobody was signed in.
   Added, plus agentd now stores the profile captured at ticket login and answers a new
   `login_info` command. This needs a rebuilt wasm.

## Verification debts I paid, and one I got wrong

I had "verified" UI sign-in with a bad ticket that Bambu rejected in 4.29 s. That proved
`ticket_login` works - a server-side path. The UI goes through `build_login_info`, which
did not exist. **Two different paths, and I used one to certify the other.**

Similarly, "2 canvases" was blamed first on `resources` and then on `B3DCloud`; the pair
of md5s finally showed the bundles were identical and only the resources tree differed.

## In flight

```
CI run abd71ba   Build in progress (started 14:31Z, ~90 min)
```

Fixes queued in it:

- `build_login_info` stub + table entry (61 entries now)
- agentd `login_info` command + remembered profile
- permanent sign-in chip that survives the loading overlay
- third-party assertion narrowed to actual download URLs (the bare-word version failed
  the build on a comment)

## Next Action
When the run finishes: verify on 202 (login chip present, build_login_info answered, no
third-party URL, 37 canvases), then deploy to 211. Do not touch 211 before that passes.

## BLOCKED
A real Bambu ticket for an end-to-end UI sign-in.