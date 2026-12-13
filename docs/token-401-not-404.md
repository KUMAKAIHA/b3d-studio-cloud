# The captured response is 401, not 404 — correcting the previous conclusion

`docs/bind-list-captured.md` concluded the empty printer list was a route mismatch: the plugin asks for
`bind_list`, the backend serves `bind`. That was **inferred** from probing the API separately. This round
captured the response as well, and the inference does not hold.

## What the recorder saw, requests and responses paired

    REQ  GET /v1/iot-service/api/user/applications/GLOF3813734089-.../status   HTTP/1.1
    REQ  GET /v1/user-service/my/tasks?limit=5&offset=0&status=0               HTTP/1.1
    RESP HTTP/1.1 200 OK
    RESP HTTP/1.1 401 Unauthorized

Order by timestamp pairs them: the `applications/<serial>/status` call is the 200 (it addresses a device
serial, no user token), and `my/tasks` is the **401**.

`bind_list` never appears in this capture. The plugin stops before issuing it, because the call immediately
before it is unauthorised.

## Why the earlier inference looked right

Probing the API directly from a shell shows `bind_list -> 404` and `bind -> 401`. Both facts are real. What
the probe could not show is **which call the plugin reaches first**, and in what order the plugin gives up.
The separate 404 is the API's answer to a request the plugin never made during this run.

That is the trap worth recording: two true observations (`bind_list` is 404; the plugin uses `bind_list`)
compose into a plausible story that a third observation, the response status, disproves.

## What the failure actually is

The plugin holds a login (`is_login=1`, `user_name` resolves) but its **access token is not accepted** by
`/v1/user-service/...`:

    my/tasks                                       401 Unauthorized
    applications/<serial>/status                   200 OK      (no user auth)

Everything that needs the user's cloud identity stops at 401, and the device list is one of those.

## Second failure found while cleaning up

Reverting `/etc/hosts` with `sed -i` failed: `sed: cannot rename /etc/sedSxFHND: Device or resource busy`.
`/etc/hosts` is a bind mount inside the container, so the replace-file pattern cannot work; it needs an
in-place rewrite (`cp backup over the path`). While that stood, the container resolved `api.bambulab.cn`
to 127.0.0.1 and every API call returned 000 - the diagnostic tool had broken the service it was measuring.

Restored in place and verified:

    hosts redirects        0
    self-signed CA in bundle 0
    127.0.0.1:443 listeners 0
    /tmp/tls               removed
    api.slicer/resource    200
    healthz                200
    live md5               dfa76111     cloud symbols 65     plugin md5 unchanged

## Next step

Look at why the token is rejected rather than at routes: compare what the plugin sends in
`Authorization` against what a fresh sign-in yields, and check whether the token in the session predates
the current auth scheme. The recorder in `deploy/tls-recorder.cjs` logs request lines and statuses only,
so a header-aware variant is the next instrument - and it must be reverted with an in-place copy, not
`sed -i`.