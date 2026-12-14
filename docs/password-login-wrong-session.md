# Password login signs in a session the browser never uses

The password form works, the endpoint returns `ok:true`, and the printer list stays empty anyway. This
round found why, and it is structural rather than a bug in the endpoint.

## How sessions actually work

`gateway.mjs` says it plainly (lines 3-7):

    browser --ws--> gateway --unix--> agentd(child per session) --> api.bambulab.cn
    "Each WebSocket connection gets its own agentd connection, so its own forked child, so its own Bambu
     agent. No account table, no shared state: the identity is whatever that child signs into."

Measured, two live connections at once:

    A is_login -> 1        B is_login -> 1
    A logout   -> 0        A is_login -> 0        B is_login -> 1

One session's logout does not touch the other. That is the multi-account isolation working as designed:
each browser tab is a separate plugin instance with its own config directory (`s000001`, `s000002`, ...).

## Why that breaks password login

`login.mjs`'s `agentd(cmd, payload)` helper opens a **new** unix connection for every call, sends one
command, and closes. So the sequence the endpoint performs is:

    open connection  ->  change_user(payload)  ->  close connection

and `change_user` only changes the state of the instance it ran in. Measured inside one connection:

    user_name(before)  -> "17673095233"
    change_user        -> 0
    user_name(after)   -> "PROBE_ACC"        <- it did change, in THIS instance
    login_info(after)  -> {name:"PROBE_NAME"}
    is_login(after)    -> 1

and from a *different* connection immediately afterwards:

    user_name -> "17673095233"               <- unchanged, the seeded value

So the endpoint signs in a throwaway plugin instance, reports success, and destroys it. The browser's
WebSocket session - the one that actually renders the printer list - never learns anything.

`change_user` also does not write the config to disk (conf files stay at the 768-byte template, count of
files >768 bytes stayed 0 across the attempt), so nothing is inherited by later sessions either.

## What this invalidates

Every 'login succeeded' signal in the last rounds is meaningless as a measure of the browser's state:

    POST /cloud-login/password-login -> {"ok":true}          signs in a temporary instance
    GET  /cloud-login/whoami         -> signed_in:true        asks another temporary instance
    GET  /cloud-login/status         -> signed_in             reflects the temporary instance's verdict

The chip consequently shows the *seeded* account (name resolved from the 768-byte template), which is
why it displayed `17673095233` while `login_info` reports `KUMAKAIHA` - two temporary instances answering
from different states.

## The direction that cannot work, and the one that can

Cannot: keep calling `change_user` over a short-lived connection. The state dies with the connection.

Can, and is the shape the existing code already has for tickets: `ticket_login` runs *inside the session
that asked for it* - the gateway forwards the command over the same websocket-bound agentd connection the
page is using. A password login must be routed the same way: the page asks, the command travels down the
page's own connection, and `change_user` runs in the instance the page is actually talking to.

Concretely, one of:

1. an agentd command `password_login` that does the API exchange **and** the change_user inside the
   session (agentd already has the http stack via the plugin, and `ticket_login` is the template);
2. `login.mjs` holding the browser's agentd connection open for the exchange instead of opening its own;
3. the page sending the credentials to the app over `wx.postMessage`, the same channel `get_localhost_url`
   uses, so the app performs the login in its own session.

Until one of those exists, the password form should not claim success - it should say the sign-in applied
to a temporary session. That is cosmetic, but a green tick that leaves an empty printer list is worse.