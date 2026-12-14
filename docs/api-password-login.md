# The sign-in can bypass the browser entirely: the API takes a password

`docs/cloudflare-blocks-signin.md` concluded that a sign-in from this network is blocked, because every
`bambulab.cn` web page sits behind a Cloudflare challenge that a real Chromium could not pass (30 s,
title stayed `请稍候…`, no form). This round found a path that does not involve that page at all.

## The endpoint, measured

    POST https://api.bambulab.cn/v1/user-service/user/login
      {"account":"...","password":"..."}
        -> {"code":1,"error":"Incorrect account or password."}

`api.bambulab.cn` is **not** behind the challenge (200 on every probe while the web hosts returned 403), so
this call works from here. The error is a genuine credential check, not a captcha demand - confirmed with
two different bogus accounts, both `Incorrect account or password.`

The same endpoint also accepts a verification code:

    POST .../user/login  {"account":"...","code":"123456"}
      -> {"code":1,"error":"Code does not exist or has expired; please request a new verification code."}

but the code path is gated by Geetest:

    POST .../user/sendsmscode  {"phone":"..."}
      -> {"error":"We need to confirm that you are not a robot.",
          "captchaId":"...", "apiServers":["gcaptcha4.geetest.com", ...]}

So: **password login needs no captcha and no browser; SMS login does.** That difference decides the route.

## Why this is usable by the deployment

`ticket_login` ends by calling `api.change_user(agent, info.dump())` with a payload of

    {"data":{"refresh_token":...,"token":...,"expires_in":...,"refresh_expires_in":...,
              "user":{"uid":...,"name":...,"account":...,"avatar":...}}}

(agentd.cpp:744-754). The access token in that payload comes from `get_my_token`, which is exactly what the
login endpoint returns. So the ticket is only a way to obtain a token, and a token obtained directly is the
same input to the same call.

Nothing in the existing chain needs to change: the callback server already hands a token to `change_user`
and reports `signed_in`; what changes is where the token comes from.

## What is NOT claimed

No login was performed with a real account, so it is not yet proven end to end that a token from this
endpoint satisfies `change_user` and yields `server_connected=1`. What is proven:

    the endpoint exists, is reachable from this network, and validates credentials without a captcha
    its response is the same token material `ticket_login` consumes
    the challenge that blocked the browser does not apply to it

Proving the last step needs one real credential, because only a valid account yields a token to try.

## The three ways to finish, in order of practicality

1. **API password login** - user supplies account + password once; the server calls the endpoint, gets a
   token, feeds `change_user`, and the session is signed in with no browser involved. Also sidesteps the
   desktop-app seed entirely.
2. **A device that can pass the challenge** - phone or home network completes the official page, and the
   resulting config directory is copied to `/var/lib/b3d/preseed/`.
3. **Accept no interactive login here** and say so, instead of leaving a button that leads to an
   interstitial.

Option 1 is the only one this deployment can perform without the user's browser.