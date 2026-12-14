# The sign-in page is behind a Cloudflare challenge this network cannot pass

`docs/login-chain-complete.md` said the remaining step is a human sign-in and that 'a normal desktop
browser usually passes' the challenge recorded in `docs/LOGIN.md`. This round tested that claim instead of
repeating it. It does not hold from here, and telling someone to go sign in would have wasted their one
attempt.

## What was measured

curl sees a 403 with Cloudflare's markers - a JavaScript challenge, which curl cannot run, so that alone
proves nothing about a browser. So it was loaded in a real Chromium:

    chromium, https://bambulab.cn/sign-in
      final url  https://bambulab.cn/sign-in
      title      请稍候…
      body       "bambulab.cn 正在进行安全验证 / 本网站使用安全服务防护恶意自动程序"
      reached sign-in form:  false   (after 30 s of polling)
      responses  307 /sign-in, 403 /sign-in, 200 /cdn-cgi/challenge-platform/...

The challenge page loads its scripts and never hands over the form. Not a cold start - 30 seconds of
re-loads with growing waits, and the body stayed on the interstitial.

Reproducible, and not page-specific:

    https://bambulab.cn/        403
    https://bambulab.cn/zh      403
    https://bambulab.cn/sign-in 403
    https://api.bambulab.cn/v1/iot-service/api/slicer/resource   200   (API is not challenged)

from both the host and the container, with the egress address 3.115.7.192 - a datacenter range, which is
what these challenges are aimed at.

## Why the earlier note was wrong

`LOGIN.md` recorded the challenge and concluded a normal browser usually passes it. That is true of a
residential connection and false here: the test was run from the machine that would serve the popup, and
the exit IP is the thing being judged, not the browser's capabilities. The document's own measurement
(`403, then a Cloudflare challenge page`) was right; the interpretation added a hope.

## What this means for the one human step

The sign-in page opens in the **user's** browser, not on this server - so the outcome depends entirely on
their network. The bridge already does the right thing (`b3d-login-bridge.js:330` opens
`https://bambulab.cn/sign-in` with `window.open`; line 266 reports `location.origin + '/cloud-login'` as
the callback), so nothing needs changing on this side.

Two cases:

    user's browser is on a normal residential/mobile connection   challenge likely passes, sign-in works
    user's browser is also behind a challenged egress            same interstitial, no form, no ticket

The only way to tell them apart is to try it - but the honest statement is that this server cannot
substitute for that attempt, and the API has no login endpoint to fall back on:

    /v1/user-service/user/login          404
    /v1/user-service/auth/login          404
    /v1/user-service/user/ticket-login   404

## If the user's network is also challenged

The remaining options are all outside this codebase:

1. open the sign-in page on a phone (mobile networks are challenged far less) and complete it there - but
   the ticket has to come back to the server, so the redirect target must be reachable from the phone;
2. sign in with the desktop BambuStudio on a machine that can pass, then copy its config directory over
   `/var/lib/b3d/preseed/` - the route `docs/SEED-SESSION.md` describes, and the only one that bypasses
   the browser entirely;
3. accept that this deployment cannot host interactive Bambu sign-in from its own network and say so,
   rather than leaving a login button that leads to an interstitial.

## State

    nothing changed this round: no code, no container, no config
    202 healthz 200, base_url correct, container b3d-adm:loginfix-1214-0833 running
    211 untouched