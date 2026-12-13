# The seed is from Dec 7 and no session ever refreshed it

This is the root cause behind the empty printer list, and it is not the route the previous documents went
hunting for. It was found by comparing the session config files, not the traffic.

## The measurement

Every agent gets its own config directory, seeded from `/var/lib/b3d/preseed` at start-up. If a real
sign-in ever succeeded, the plugin would write the refreshed token into that directory and the file size
would grow beyond the template.

    md5  afa0b321dc8e9f03287464a779daf4e7  /var/lib/b3d/preseed/BambuNetworkEngine.conf   768 B   Dec 7 18:19
    md5  afa0b321dc8e9f03287464a779daf4e7  agents/s000001/BambuNetworkEngine.conf      768 B
    md5  afa0b321dc8e9f03287464a779daf4e7  agents/s000030/BambuNetworkEngine.conf      768 B   (newest)

    files larger than the 768-byte template:  0

Thirty sessions across seven days, every one carrying a byte-identical copy of the December 7 template.
There has never been a write.

## What that explains, exactly

The command split is the signature:

    local state, answered from the config in microseconds
      is_login     1        3 ms
      user_name    17673095233   2 ms
      user_id      682368263     3 ms
      user_avatar  /b3d-avatar/avatar/b56a3160-...  2 ms

    anything that needs the server, all failing
      user_info    -1  -1
      user_presets -1  {}
      user_tasks   -1
      my_message   -1  404
      query_bind    0  404

`is_login` reports what the config says, not what the server accepts. The GUI therefore shows a signed-in
account (name, avatar, id all resolve locally) while every cloud call is unauthenticated - which is
exactly the reported symptom: signed in, no printers.

## Why the earlier conclusions did not reach it

They all treated the traffic as the evidence. The traffic was real, but its meaning was misread twice:

    404 on bind_list          the route the plugin asks for, genuinely absent
    401 after the rewrite     the endpoint's answer to an unauthenticated caller

Both are true of the requests observed, and neither is the cause: the requests carry no usable credential
to begin with. Comparing two local files settled it in one command; three rounds of instrumenting TLS did
not.

## The fix

Sign in once with a real Bambu account so the plugin writes a fresh token into the seed, then let it
propagate:

    1. open the deployment, sign in through the official flow (the page's cloud-login, not the admin login)
    2. confirm a config grew past 768 bytes:
         docker exec <c> sh -c 'find /var/lib/b3d/agents -name BambuNetworkEngine.conf -size +768c | wc -l'
    3. copy that file over /var/lib/b3d/preseed/BambuNetworkEngine.conf so every future session inherits it

Step 2 is the acceptance signal - without a file that grew, the sign-in did not take, and no amount of
route work will produce printers.

## State

    service untouched this round: no binary, bundle or config change
    202 healthz 200   211 healthz 200   live md5 dfa76111   cloud symbols 65