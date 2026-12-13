# Every endpoint needs a token; the 200s were the instrument's

`docs/auth-contract-measured.md` concluded the plugin' s token was accepted by user-service because
`POST /v1/user-service/user/consent` returned 200 in one capture, while iot-service refused it with 401.
This round tested the validation order directly and that conclusion does not survive.

## The order test

    POST consent   no body, no token     400
    POST consent   no body, fake token   400
    POST consent   body,    no token     400
    POST consent   body,    fake token   400

`consent` answers 400 to **everything**, including a well-formed body. It never validates the credential at
all in these calls, so its responses say nothing about whether a token is good.

Contrast with an endpoint that does check:

    GET my/tasks   no token              401
    GET my/tasks   fake token            401

401 for both, so `my/tasks` validates first and rejects placeholders - as expected.

## What this retracts

    "the plugin's token is accepted by user-service"   - unsupported; consent never reached validation
    "the token is valid but iot-service refuses it"    - the first half was never established

That 200 came from the recorder, not the server. A recorder that re-originates TLS and does not forward a
request body faithfully will produce an answer to a request the server never saw in that form. The lesson
is the same one the previous two rounds paid for: an observed status is only evidence about the system if
the instrument that produced it forwards the request intact.

## What is actually established about authentication

Every endpoint that needs a user identity answers 401 to an unauthenticated caller:

    /v1/iot-service/api/user/bind     401
    /v1/iot-service/api/user/print    401
    /v1/user-service/my/tasks         401

and the only 200s are routes that take no user identity:

    /v1/iot-service/api/user/applications/<serial>/status   200   (device serial)
    /v1/iot-service/api/slicer/resource                     200   (public)

So the contract is consistent and the plugin's 401 means exactly what it says: the request carried no
credential that endpoint accepts.

## Where the fault therefore stands

Two independent things, one confirmed and one still open:

    confirmed   the plugin asks for /user/bind_list, which the backend does not serve (404 -> rewrite gives 401)
    open        whether the plugin attaches its token to iot-service calls at all - the 401 is consistent with
                a missing header, and no capture so far has shown a header on an iot-service request

The second is exactly what the header-dump recorder was built for, and it has now failed to produce a
capture four times: three from a deleted binary, once because `set -eu` aborted the run between the
listener check and the restart.

## Service state

    healthz 200   api 200   hosts 0 redirects   443 no listener   CA 0 self-signed
    agentd running under its supervisor (stabilised: exited-count 6 -> 6 over 10 s)

No binary, bundle or config was changed in this round.