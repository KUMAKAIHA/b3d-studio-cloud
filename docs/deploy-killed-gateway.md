# I killed the gateway instead of the login server, and the container shut itself down

This round tried to deploy a password-login endpoint. The code was fine and passed `node --check`. The
deployment took the site down for several minutes, and the cause was a shell pattern I wrote carelessly,
not the feature.

## What happened, in order

    backup ok            login.mjs 15340ced -> backup
    deploy ok            new file 751a959d
    restart step         'kill 38'
    then everything      healthz 000 x5, then rollback, then healthz 000 x5

pid 38 was **not** the login server. The match string I used was

    case "$c" in 'node /opt/b3d/login.mjs '*) kill -TERM $p ;; esac

with the trailing space inside the quoted pattern, and it selected a different node process - the
gateway. The container's entrypoint runs

    wait -n $APID $GPID $LPID $MPID $NPID
    echo "[b3d] a daemon exited; shutting down"
    kill $APID $GPID $LPID $NPID; wait; exit 1

so the moment the gateway died the entrypoint began shutting everything down: nginx was killed too, and
`healthz` answered 000 because nothing was listening any more. The rollback branch then restored the
*file* correctly - and still saw 000, because the container was already tearing itself apart. A file
rollback cannot fix a dying container.

## Recovery

    docker restart b3d-adm      -> running, healthz 200 on the first poll

after which all five daemons and all five ports were back (8100/8101 nginx, 8200 gateway, 8300 admin,
13618 login), `/password-login` answered 404 (the rollback of the file had indeed taken), the live bundle
was untouched (md5 dfa76111, 65 cloud symbols), and real-browser acceptance was ALL PASS.

## What the failure teaches

1. **Never kill a process by a pattern you have not printed first.** `kill` loops over `/proc/*/cmdline`
   are convenient and silently over-match: one wrong quote inside a `case` pattern selects a sibling. Print
   every candidate and confirm the list before terminating anything.
2. **A supervision model that exits the container on any daemon death turns one bad kill into a full
   outage.** The entrypoint's `wait -n` is deliberate (a dead gateway means the product is broken), so the
   operator rule is stricter, not looser: restart only the pid you identified, never a set.
3. **File-level rollback is not service-level rollback.** The revert restored 15340ced and then reported
   000 five times. Recovery had to be `docker restart`. Scripts that claim to roll back must check the
   service, not the artifact.

## The feature itself

Still unimplemented in the running container. The endpoint was written and syntax-checked
(`/opt/b3d/login.mjs` patched, 232 lines, `node --check` clean), then reverted when the deploy went wrong.
The code is kept so the next attempt does not rewrite it: the blocker was the restart method, which for
this container should be `docker restart b3d-adm` (the entrypoint starts every daemon itself), not a
targeted kill.