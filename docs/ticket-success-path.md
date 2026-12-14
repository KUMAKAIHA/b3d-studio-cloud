# The success path of the ticket exchange is consistent; the session that exists is not connected

`docs/login-chain-complete.md` proved the failure path (`ticket rejected`). The success path had never
been checked, and if its reply format did not match what the callback parses, the one real sign-in would
have been wasted. This records that it matches - and what the plugin reports about the session it
currently holds.

## The format matches

agentd's `ticket_login` success reply (`agentd.cpp:761`):

    send_ok(id, std::to_string(crc) + "\t" + (ok ? "1" : "0") + "\t" + info.dump());

the callback's parse (`gateway/login.mjs:112`):

    const parts = (r || '').split('\t');
    const ok = parts.length > 1 && parts[1] === '1';

Same separator, same position, same literal. `ok` becomes true on a real exchange, `state.phase` becomes
`signed_in`, and the page polls that. So there is no mismatch to fix - the only missing input is a real
ticket.

## What the plugin reports right now

Asked directly over the agentd socket (no browser, no instrumentation):

    connect_server     -> rc 0     (the plugin says it connected)
    server_connected   -> 0        (the plugin says it is NOT connected)
    plugin event        -  user_login  0\t1

`0\t1` is the pair (online, login): **login=1, online=0**. A local record of a sign-in with no live
server connection - exactly the state `docs/seed-never-refreshed.md` predicted from the seed being an
untouched template, and exactly why the device list is empty.

Two things this rules out, by measurement rather than argument:

1. the callback parse is not the reason a sign-in would appear to fail;
2. `connect_server` returning 0 is not proof of a connection - the plugin's own
   `server_connected` stays 0 immediately after it, so `ticket_login`'s precondition
   (`if (connect_server && !is_server_connected) connect_server(agent)`) does not bring the transport up.
   The token exchange after it therefore runs against a plugin whose HTTP stack has not completed a
   connection - which is consistent with the 401s seen in earlier rounds without needing a new cause.

## Consequence for the one human step

The remaining action is unchanged and still the only one that helps:

    open https://192.168.100.202:8098/cloud-login/start in a normal browser and sign in

with the two acceptance signals:

    docker exec b3d-adm sh -c 'find /var/lib/b3d/agents -name BambuNetworkEngine.conf -size +768c | wc -l'
    docker exec b3d-adm sh -c 'find /var/lib/b3d/agents -path "*/certs/*" -type f | wc -l'

If a real ticket also leaves `server_connected` at 0, the failure is now attributable to the plugin's
connection layer rather than to this gateway, and that is a different investigation with a different
owner.