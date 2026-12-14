# The plugin is not UPX-packed, and the bind route that matters does exist

Two corrections to `docs/bind-is-not-a-list.md`, which concluded the library was packed and its routes
therefore unreadable.

## Not packed

    strings | grep -c UPX        -> 1      (matched random bytes: _Upx, upx6, UPXcZ, UPx8, 5upX)
    grep -aob "UPX!"             -> nothing
    readelf -S                   -> 0 section headers

A real UPX-packed ELF carries the `UPX!` magic and its own loader stub. This file has neither. What it has
is a zeroed section table - stripped by the linker, not packed. The distinction matters because it means
the strings ARE readable, which the same file proves: `bambu_network_` appears 134 times.

## What is readable, and what is not

    visible      bambu_network_bind, bambu_network_bind_detect, bambu_network_ping_bind,
                 bambu_network_request_bind_ticket, bambu_network_query_bind_status,
                 bambu_network_unbind, bambu_network_post_device_region

    not visible  any /v1/... URL path

So the exported function names survive; the request paths do not exist as literals. The plugin builds
them at runtime (concatenation, or a table that is not stored as plain text). Reading the binary cannot
answer 'what URL does query_bind_status call' - that has to come from observing it.

## The route does exist server-side

    GET  https://api.bambulab.cn/v1/iot-service/api/user/bind    -> 401
    POST https://api.bambulab.cn/v1/iot-service/api/user/bind    -> 405
    PUT  ...                                                     -> 405
    with X-BBL-Client-Type/Version/Name headers                  -> 401

401 means "authenticate first", 405 means "wrong method" - both prove the path is routed. `bind_list`,
which earlier rounds assumed was the listing path, is 404 with or without a token: that route does not
exist on this API.

A calibration check on a route I expected to exist, `/user/region`, is also 404 - `post_device_region`
clearly calls something else. Guessing paths from names has now failed twice in a row, which is the
argument for observing rather than guessing.

## What `query_bind` returning 404 actually tells us

    rc=0, code=404, body={"error_msg":"404 Route Not Found"}   for payload '', '0', '/dev_id', 'CN'

rc=0 means the plugin made the call and got an answer; the 404 came from the server. Combined with the
401/405 above, the plugin is requesting a URL that is not routed. That is a defect on our side of the
exchange and could be fixable here - but only once the actual URL is known, and the binary will not say.

## The measurement to run next

Observe the request instead of inferring it: put a TLS recorder in front of api.bambulab.cn inside the
container and run query_bind once, then read the path off the request line. Earlier rounds built such a
recorder (`deploy/tls-recorder.cjs`) and then misread its output twice; the difference now is that there is
one specific question to answer (the exact path and method for query_bind_status) rather than a general
'what is happening' hunt.