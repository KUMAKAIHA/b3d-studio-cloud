# The two auth layers, measured without the plugin's cooperation

Follow-up to `docs/rewrite-proves-two-layers.md`. That document showed the rewrite turns the device-list
404 into a 401. This round tried to learn why the token is accepted by one service and refused by another,
and records both what was learned and why the instrument could not deliver the rest.

## What the endpoints require, measured directly (no plugin involved)

    GET  /v1/iot-service/api/user/bind                     401  {"code":4,"error":"Please login.","message":""}
    GET  /v1/iot-service/api/user/print                    401
    GET  /v1/iot-service/api/user/bind_list                404
    GET  /v1/iot-service/api/user/applications/<sn>/status 200   (device serial, no user identity)
    GET  /v1/iot-service/api/slicer/resource               200   (public)
    GET  /v1/user-service/my/tasks                         401
    POST /v1/user-service/user/consent                     400  {"field":"consentBody is not set"} without a body

Two facts follow that matter for the diagnosis:

1. A missing or fake bearer never produces 200 anywhere - checked with a placeholder token against bind and
   my/tasks, both stay 401. So the 200 the recorder saw on `user/consent` came from a token that endpoint
   accepted.
2. Every endpoint that needs a user identity answers 401; the only 200s are the two that take a device
   serial or nothing. That is a consistent server-side contract, not a broken one.

## What could not be measured, and why that is the finding

The question left is whether the plugin sends the same credential to both services. Answering it needs a
header dump from the plugin's own traffic. Three runs of the recorder produced no capture, and the cause
was found to be mundane and mine:

    docker cp /tmp/tls-recorder.cjs ... >/dev/null   # the local file had already been deleted in a cleanup
    node proxy.cjs                                  # -> MODULE_NOT_FOUND, recorder never ran

The redirection hid the copy failure, so the run reported 'recorder up' while nothing was listening. Every
capture printed empty for that reason, not because the plugin made no requests.

## The instrument rules this round added

1. Never redirect a copy's stderr to /dev/null in a setup step. `docker cp` failing is exactly the case
   where a silent success claim is wrong.
2. Assert the listener exists before claiming the recorder is up - the run did print a listener count, and
   it was 1, but that check ran before the copy that mattered on the later runs; the assertion has to be on
   the process that owns the port, not the port alone.
3. Keep the instruments under version control so a cleanup cannot delete the only copy. `deploy/tls-recorder.cjs`
   is now committed, which is what made this failure possible to diagnose.

## State of the service after all of it

    healthz 200      api 200      hosts redirects 0      443 listeners 0
    CA self-signed entries 0      agentd running         live md5 dfa76111
    session dirs 29 (all non-empty, 868 KB total - left alone; they may carry login state)

Nothing about the deployment changed this round. No binary, no bundle, no config.

## What would actually answer the remaining question

A recorder that is started from a path that exists and is verified by reading its own LISTEN line, then a
single GUI load, then a comparison of the two services' Authorization fingerprints. That is a small,
bounded next step - and it is blocked only on doing the setup in the right order, not on anything about
the server.