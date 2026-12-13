# Three conclusions about the empty printer list, and the evidence that settles it

The fault has been described three times in this repository. The first two were wrong. This records all
three with the measurement that decided each, because the sequence is more useful than the final answer.

## Attempt 1: 'the plugin version predates the API route'

Based on: the plugin reports `02.09.02.50`, the repo is built for `02.09.02.62`, and `docs/plugin-provenance.md`
then showed no newer Linux copy exists to swap in.

Disproved by: the app itself - `m_networking_compatible=1` at GUI_App.cpp:2258, five times in one capture.

## Attempt 2: 'the route moved - the plugin asks for bind_list, the backend serves bind'

Based on: a TLS capture showing `GET /v1/iot-service/api/user/bind_list?dev_ids=`, plus a direct probe
showing `bind_list -> 404` and `bind -> 401`.

Disproved by: adding response logging. The captured responses were **200 OK** (applications status, consent).
The 401 seen in this same round came from the recorder itself - it re-terminated TLS per connection, so
callers paid two handshakes and timed out.

## Attempt 3: 'the access token is rejected'

Based on: that 401.

Disproved by: an auth-aware capture - `POST /v1/user-service/user/consent` carries `Bearer len=142` and
returns **200 OK**. The token is valid and accepted. That 401 was an artefact of the instrument.

## What is actually true, measured

    plugin reaches the API with a valid Bearer token      consent 200, auth header present
    device-specific routes work                          applications/<serial>/status 200
    the device-list route does not exist                 bind_list 404
    the same route on the other host is refused           bambulab.cn/bind_list 403
    alternative shapes do not exist either               /bind/list, /api/v1/..., /api/.../bind  all 404

So the original problem statement stands as the only one the evidence supports: **the plugin requests a
device-list path the backend no longer serves, while every other part of the chain works.**

## Why the middle conclusions were attractive

Each was built from facts that are individually true:

    'plugin version is old'            true, and irrelevant
    'bind_list returns 404'            true of a direct probe
    'a 401 appeared during capture'    true, and caused by the recorder

None of those is a lie; each is a fact in the wrong role. The pattern to avoid is treating a true
observation as if it explained an observed failure, without checking that the observation came from the
same path and the same instrument that produced the failure.

## Instrument rules learned (all three cost a round)

1. A recorder that re-originates TLS changes the timing of what it measures. Log the response, not just
   the request, and treat any new 4xx/401 under the recorder as suspect until reproduced without it.
2. `/etc/hosts` inside this container is a bind mount. Restoring with `sed -i` fails (`Device or resource
   busy`) and leaves the container resolving the API to 127.0.0.1 - the tool breaks the service. Restore
   with `cp backup /path` and assert zero redirects afterwards.
3. `pkill -f /tmp/tls/proxy.cjs` misses a process whose cmdline is `node proxy.cjs`. Kill by scanning
   `/proc/*/cmdline`, then assert the port is free.
4. A trap that restores on EXIT must have the trigger inside the window; the first run restored before
   the browser ever ran and captured nothing.

## Next

The remaining question is not diagnostic - it is what to do about a route the backend dropped.
`docs/plugin-provenance.md` established that the official Linux release ships no plugin, so no newer
copy exists among the release assets. This needs the plugin's actual supplier, or a build that speaks
the current route.