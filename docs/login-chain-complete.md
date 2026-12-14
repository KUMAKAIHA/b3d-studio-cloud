# The login chain is complete; it needs a real ticket

After the base_url fix and the container rebuild, the whole sign-in path was exercised end to end with a
deliberately invalid ticket. Everything on this side answers correctly.

## The test

    GET /cloud-login/get_localhost_url
      -> {"response":{"base_url":"https://127.0.0.1:8098/cloud-login"}}

    GET /cloud-login/callback?ticket=not-a-real-ticket&redirect_url=x
      -> 302 (redirect back to the page)

    GET /cloud-login/status
      -> {"phase":"failed","detail":"ticket rejected"}

`ticket rejected` is the plugin's own verdict, produced after agentd handed the ticket to the real
`libbambu_networking.so` and the Bambu API refused it. That is the shape `docs/LOGIN.md` recorded:

    browser -> nginx /cloud-login/ -> login.mjs :13618 -> gateway :8200 -> agentd -> plugin -> api

Every hop answered. The only missing ingredient is a ticket Bambu will accept, which requires a human to
complete their own sign-in - and the page now tells the browser a reachable address to come back to.

## Also closed this round: a rollback container that could steal the port

The previous round kept the pre-rebuild container as `b3d-adm-prev-*`, created with
`--restart unless-stopped` and the same `8098->8100` mapping. Stopped containers with that policy do not
come back on their own (observed: 20 s, status `exited` throughout), but leaving a dormant container that
both claims the port and is policy-set to restart is a trap for whoever starts it later - it would fail to
bind and the running service would be the one blamed.

    docker update --restart=no b3d-adm-prev-1214-0837
    -> restart=no, status=exited

The live container keeps `unless-stopped`; only the rollback copy is pinned off.

## State

    b3d-adm            b3d-adm:loginfix-1214-0833  Up (healthy)  8098->8100
    b3d-adm-prev-*     b3d-admin-test             Exited        restart=no (rollback, inert)
    healthz            200
    cert               61:37:E2:04:... (the original, restored last round)
    base_url           https://192.168.100.202:8098/cloud-login
    callback           302 -> status: ticket rejected (chain verified)
    bundle             md5 dfa76111, 65 cloud symbols
    211                healthz 200, untouched

## What is left is one human step

    open https://192.168.100.202:8098/cloud-login/start in a normal browser and sign in

then verify the session actually wrote a credential:

    docker exec b3d-adm sh -c 'find /var/lib/b3d/agents -name BambuNetworkEngine.conf -size +768c | wc -l'
    docker exec b3d-adm sh -c 'find /var/lib/b3d/agents -path "*/certs/*" -type f | wc -l'

Both must be non-zero. Copy that session directory over `/var/lib/b3d/preseed/BambuNetworkEngine.conf`
and every future session starts signed in.