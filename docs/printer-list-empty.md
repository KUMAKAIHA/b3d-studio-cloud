# Why the printer list is empty although the account is signed in

Reported symptom: signed in to the Bambu account, no printers visible. Status at investigation time:

    is_login          = 1                  the plugin holds a valid session
    user_name         = 17673095233        the account is resolved
    avatar            = 200, 123116 bytes  fetched through the local proxy
    GET /cloud        = 101                websocket upgrade succeeded
    query_bind        = 404 Route Not Found
    ping_bind         = -5
    user_info         = -1 -1
    my_message        = 404 page not found

So the browser, the bridge, the websocket and the account identity all work. What fails is every call that
asks the Bambu backend for device data.

## What was ruled out, each with the measurement

| hypothesis | test | result |
|---|---|---|
| no network from the container | `curl` inside container to api.bambulab.cn | 200 - ruled out |
| IPv6 chosen and unroutable | `curl -6` -> 000, but `getent ahosts` inside the container returns IPv4 first; pinned the host to IPv4 and re-ran the diagnostic | identical results - ruled out |
| MQTT port blocked | `openssl s_client -connect cn.mqtt.bambulab.cn:8883` | CONNECTED - ruled out |
| login lost | is_login=1, user_name resolved, avatar fetched | ruled out |
| websocket broken | nginx access log shows `GET /cloud` 101 | ruled out |
| local proxy rewrites the API path | the three `/bambu-api/` entries in the access log are all `curl/7.88.1` - my own probes | the plugin does NOT use the proxy at all |

A first pass also reported every external host as 'closed' because `/dev/tcp` is unavailable in this
container's `dash`. A control test (`/dev/tcp/127.0.0.1:8200`, known open) failed the same way, which
voided that whole batch of results. Recorded because it is the kind of false negative that reads as evidence.

## What the failure actually is

The plugin requests a device-list path that the current backend does not serve. `query_bind` returns the
body the plugin got from the API:

    {"error_msg":"404 Route Not Found"}

That is the API gateway's own wording, so the request reached Bambu and was rejected as an unknown route -
not blocked locally. Probing the API directly confirms which routes exist:

    /v1/iot-service/api/user/bind         401   exists, wants a token
    /v1/iot-service/api/user/print        401   exists
    /v1/iot-service/api/user/bind_list    404   does not exist
    /v1/iot-service/api/user/machine/list 404   does not exist

and the version skew that explains why the plugin asks for something else:

    plugin .so       02.09.02.50
    agentd built for 02.09.02.62
    agentd reports   02.09.02.50   (value comes from the plugin)

The plugin is older than the API it is talking to. Its bind request predates the current route, so the
gateway answers 404 and the GUI shows no devices. Both hosts carry the identical plugin binary
(md5 d0202acf9786415d2eb59c49c4c68a54, dated Nov 11), so this is not host-specific and not something the
211 upgrade introduced.

## What was NOT done

No fix. Replacing the plugin means shipping a newer `libbambu_networking.so` from a BambuStudio release
that matches the current API, and that touches the one closed-source binary the whole design rests on.
Guessing at a route, or patching agentd to call a different one, would be inventing behaviour rather than
matching the desktop app - which is the opposite of the 1:1 requirement.

## The next concrete step

Obtain the plugin from a current official BambuStudio release and compare its version string and the
routes it requests, then decide whether to swap it. Everything else in the chain is proven working.