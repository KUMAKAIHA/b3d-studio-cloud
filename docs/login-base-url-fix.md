# The sign-in link pointed at the user's own computer

The cloud login has been failing with `no ticket in callback`. The cause was a single wrong string, and it
had nothing to do with Cloudflare, the plugin, or the network.

## What the server told Bambu

Bambu's sign-in page asks the app where to send the browser back to:

    GET /cloud-login/get_localhost_url
      -> {"response":{"base_url":"http://127.0.0.1:13618"}}

`127.0.0.1` is the login server's address **inside the container**. The browser that follows the redirect
runs on the user's machine, where that address is the user's own computer. Measured from a workstation:
nothing listens on `127.0.0.1:13618` there, so the redirect (and the ticket in it) went nowhere.

Every symptom follows: Bambu completed the sign-in, redirected to an unreachable host, our callback never
ran, `/status` stayed at `failed / no ticket in callback`, and no session was ever signed in - which is what
`docs/seed-never-refreshed.md` had already established from the file side (30 sessions, all the untouched
template, empty `certs/`).

## The fix

Derive the address from the request. nginx already proxies `/cloud-login/` to the login server, so the
origin the browser used to reach us is exactly the origin to hand back:

    X-Forwarded-Proto / X-Forwarded-Host   when a proxy set them
    Host                                  otherwise
    B3D_PUBLIC_BASE                       always wins, for deployments behind something unusual

Measured after the change, from another machine over the real network:

    GET https://192.168.100.202:8098/cloud-login/get_localhost_url
      -> {"response":{"base_url":"https://192.168.100.202:8098/cloud-login"}}

## The second defect it exposed

The first attempt returned `https://192.168.100.202/cloud-login` - no port. The `/cloud-login/` block
forwarded `Host $host`, and nginx's `$host` drops the port; `443` then had no listener. Changed to
`$http_host` plus `X-Forwarded-Proto $scheme`.

    location ^~ /cloud-login/ {
        proxy_pass http://127.0.0.1:13618/;
        proxy_http_version 1.1;
        proxy_set_header Host $http_host;          # keeps the port, unlike $host
        proxy_set_header X-Forwarded-Proto $scheme;
        ...
    }

## A self-inflicted outage on the way

Restarting the login server, the kill loop matched too broadly and took nginx and the gateway down with
it - `healthz` went to 000. Restored by starting both the way the entrypoint does (`nginx` and
`PORT=8200 node /opt/b3d/gateway.mjs`), verified `healthz 200`, all five listeners back (8100 nginx, 8200
gateway, 8300 admin, 13618 login, agentd).

Lesson worth keeping: an entrypoint owns its children. Killing one child by pattern can take siblings, and
a supervisor that only restarts on container exit will not bring them back. Restart the container, or
restart exactly the pid.

## Verification

    GET /cloud-login/get_localhost_url   200  base_url = https://192.168.100.202:8098/cloud-login
    GET /cloud-login/status              200  phase idle
    acceptance                           ALL PASS - 37 canvas, 0 failed requests,
                                                   cloud round trip accepted, plugin API reachable

## What to do next

Open `https://192.168.100.202:8098/cloud-login/start` in a normal browser and sign in. On success `/status`
reaches `signed_in`, and the acceptance signal from `docs/seed-never-refreshed.md` should finally fire:

    find /var/lib/b3d/agents -name BambuNetworkEngine.conf -size +768c | wc -l     # non-zero
    find /var/lib/b3d/agents -path '*/certs/*' -type f | wc -l                     # non-zero

Then copy that session's config directory over `/var/lib/b3d/preseed/BambuNetworkEngine.conf` so every new
session starts signed in, and the printer list has something to list.