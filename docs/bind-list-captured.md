# The plugin asks for `bind_list`; the backend serves `bind`

Previous documents inferred this. This one records it as a direct observation.

## How it was observed

The plugin's strings are obfuscated, so the request was captured instead of read: a TLS terminating
recorder inside the container, its certificate added to the CA bundle, `api.bambulab.cn` pointed at
127.0.0.1 in `/etc/hosts`, and the recorder forwarding the same bytes to the real API so the plugin kept
working. Reversible: `/etc/hosts` and the CA bundle backed up first, both restored afterwards.

Requests the plugin made while a real browser loaded the GUI and asked for devices:

    GET /v1/iot-service/api/user/applications/GLOF3813734089-c0cf542a0000/status
    GET /v1/user-service/my/tasks?limit=5&offset=0&status=0
    GET /v1/user-service/my/profile
    GET /v1/iot-service/api/user/bind_list?dev_ids=          <-- the device list

## Why that returns nothing

Probing the API directly (tested earlier, repeated here as the conclusion):

    /v1/iot-service/api/user/bind_list   -> 404 Route Not Found
    /v1/iot-service/api/user/bind        -> 401 (exists, wants a token)

The plugin's device-list route does not exist on the backend any more. It gets the API's own
`{"error_msg":"404 Route Not Found"}`, which is what `query_bind` has been returning all along.

## What this settles and what it does not

Settled: the empty printer list is a **route mismatch in the closed-source plugin**, not the login, not the
network, not the wasm bridge, not the stub table, and not the account. Every one of those was measured
and cleared in the preceding documents.

Not settled: the replacement. `docs/plugin-provenance.md` established that the official Linux package
ships no plugin to take, so there is no newer `.so` to drop in from the release assets. The fix needs a
plugin build that speaks `bind` - i.e. the actual source of this plugin, at a newer version.

## Side effect worth knowing

Under the recorder, `is_login` and `query_bind` took 14 s and returned empty: the recorder terminates and
re-originates TLS with no connection reuse, so each call paid two full handshakes. That is a property of
the instrument, not of the system - and it is why the capture was reverted immediately rather than left
running.

## Exact command list for the next check

    # inside the container, only while diagnosing:
    openssl req -x509 -newkey rsa:2048 -nodes -keyout key.pem -out cert.pem -days 1 \
        -subj '/CN=api.bambulab.cn' -addext 'subjectAltName=DNS:api.bambulab.cn'
    cat cert.pem >> /etc/ssl/certs/ca-certificates.crt
    printf '\n127.0.0.1 api.bambulab.cn\n' >> /etc/hosts
    # then a TLS recorder on 127.0.0.1:443 forwarding to the API's IPv4

Reverted with the backups taken at step one; `/etc/hosts` verified to contain zero redirects and the API
reachable again at 200.