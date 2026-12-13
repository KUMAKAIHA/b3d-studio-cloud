# Rewriting bind_list -> bind works; the endpoint then rejects the plugin's token

This round ran the one test that could distinguish 'wrong path' from 'wrong credential' without touching
the plugin: a TLS recorder that rewrites the device-list path while forwarding the plugin's own
`Authorization` header.

## The measurement

    before rewrite   query_bind -> 0	404	{"error_msg":"404 Route Not Found"}
    after  rewrite   query_bind -> 0	401	{"code":4,"error":"请登录账号!","message":""}

The reply changed from the API's route-level 404 to a credential-level 401. That requires:

1. `bind_list` really was the route being asked for (the rewrite matched it),
2. `/v1/iot-service/api/user/bind` really exists (the request got an application answer, not a 404),
3. the request carried **a token the endpoint does not accept** - otherwise there would be devices.

So the earlier route-mismatch conclusion was half right: it is the right route, and the route is not the
whole problem.

## Direct probes of the auth requirement, without any plugin

    /v1/iot-service/api/user/bind         401  {"code":4,"error":"Please login.","message":""}
    /v1/user-service/my/tasks             401
    /v1/user-service/user/consent         400  (needs a body - the plugin POSTs one)

`bind` answers `Please login.` to an unauthenticated caller. The rewritten request produced the same shape
with the Chinese wording, which is what the API returns to a caller whose token it does not accept.

## What the recorder also showed, and what it means

On a connection that predates the interception, requests go to the real IP and never reach the recorder -
which is why `bind_list` was absent from earlier captures while the 404 body matched the API byte for byte.
Restarting agentd under interception made the rewritten request observable and produced the 401 above.

The recorder itself logged nothing to its capture file during the last two runs even though the rewrite
clearly took effect. So the 401 is real (it came back through the command channel, not the capture),
while the per-request line-by-line log is currently unreliable and must not be trusted until it prints a
LISTEN line again.

## Where that leaves the fault

Two layers, in order:

    the plugin asks for /user/bind_list, which the backend no longer serves    (fixed by the rewrite)
    the endpoint it should ask, /user/bind, rejects the session token it holds (not fixed)

The second is why there are still no printers. It is a credential problem at the iot-service endpoint, not
a routing one. Worth checking next: whether the plugin sends `Authorization: Bearer` where the endpoint
expects a different header (the SDK uses `X-BBL-*` client headers plus token in some paths), and whether
the session predates a token-format change.

## Instrument failures found this round (all cost a run)

1. The recorder logged only the first request per connection (`reqLogged` latch) - keep-alive hid every
   later request, so the device-list call looked absent. v4 logs every complete header block.
2. The capture script read `capture3.log` while the recorder wrote `capture4.log`, and the restore trap
   deletes the directory - so every run printed an empty capture.
3. Multi-host hosts injection used `\"\$h\"` inside `sh -c` double quotes, turning `$h` literal. Harmless
   only because the loop body never ran; the single-host lines were written directly.
4. Keep-alive connections opened before the interception bypass it entirely. Restart agentd when the
   measurement requires every connection to be fresh.