# connect_server returns 0 and connects nothing - because there is no credential, not because of a bug

`docs/ticket-success-path.md` noted that `connect_server` answered 0 while `server_connected` stayed 0,
and left open whether that was an asynchronous connect or a real failure. This settles it, and the first
reading of it was my own measurement mistake.

## The measurement bug first

The first probe read the agentd socket without matching reply ids. agentd interleaves unsolicited event
lines (`-\tevent\t...`) with replies (`<id>\tok\t...`), so every 'answer' was actually an event:

    connect_server -> -\tuser_login\t0\t1        <- an event, not the reply

Corrected to accept only `<id>\tok\t<payload>` for the id it sent:

    connect_server      -> "0"        (rc 0)
    server_connected    -> "0"  at +0, +2 s, +5 s, +10 s
    refresh_connection  -> "0"        (also 'succeeds')
    is_login            -> "1"

Ten seconds with no change rules out a slow asynchronous connect. The plugin's own connection state is
genuinely 0 while `is_login` says 1.

## Why that is expected here

Three independent signals, none of them inferred from traffic:

    every session conf    768 bytes - byte-identical to /var/lib/b3d/preseed/BambuNetworkEngine.conf
    conf files >768 B     0   (all agents, and the preseed itself)
    certs/* files         0   (in every session directory)

A session that had ever exchanged a ticket would have grown its conf and left certificate material in
`certs/`. None has. So `connect_server` is being asked to open an authenticated transport with nothing to
authenticate with; the plugin reports success for the call and then has no session to report.

`is_login=1` is the plugin reading its local config, which is the untouched template - signed-in by
*appearance*, never by fact. `docs/seed-never-refreshed.md` had already established this from the files;
this round establishes that the connection behaviour follows from it, and is not a separate defect.

## What this closes, and what it does not

Closed: the hypothesis that agentd's connect precondition or the gateway is at fault. No local code change
can create a credential.

Not closed: whether a real ticket produces a live connection. That is the thing the one human sign-in
tests, and it is now the first thing whose outcome is worth reading:

    GET /cloud-login/status        -> signed_in           (ticket accepted)
    server_connected               -> 1                   (transport actually up)
    conf > 768 bytes               -> at least one file
    certs/* files                  -> at least one file

If `signed_in` appears but `server_connected` stays 0, the fault is in the plugin's connection layer and is
no longer attributable to this deployment's wiring - which is why the four-line check above is the
acceptance, not the login page's success message.

## The instrument rule

Reading a line-oriented socket without filtering by reply id means reading other people's messages.
agentd emits events on the same stream; a probe that takes the first line it sees will report an event as
the answer to its question. That is how a measurement of 'connect never completes' was produced from a
call that was never actually observed completing or failing.