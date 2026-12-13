# Reverting the ping_bind deadline patch: it made the call slower and less informative

Commit 03db2de wrapped `ping_bind` in a new `crash_isolated_ms()` with a 6 s wall-clock budget. It was
justified by a measurement (ping_bind ~1.3 s steady, the only network command with no time bound) and it
compiled, built, and deployed cleanly. Then it was measured in place, and it was wrong.

## The measurement that settles it

Real browser, 37 canvases, same host, same account, three calls each:

| build | ping_bind call 1 | call 2 | call 3 | reply |
|---|---|---|---|---|
| unpatched (after rollback) | 1195 ms | 1366 ms | 1360 ms | `-5` |
| patched (03db2de)          | 6011 ms | 6011 ms | 6011 ms | `-1` |

Two regressions, not one:

1. 1.3 s became 6.0 s - it now runs into the budget every time instead of completing.
2. The reply changed from `-5` to `-1`. `-5` is the plugin's own return code; `-1` is the sentinel this
   patch returns on timeout. Wrapping the call destroyed the value the caller actually needed.

## Why the fork was the wrong tool

`crash_isolated_ms` forks, then calls the plugin in the child. The existing `crash_isolated()` does the
same and works for `build_login_info`, `build_login_cmd`, `build_logout_cmd` and `get_user_presets`.

I first hypothesised a fork/mutex deadlock - the child inherits only the calling thread, so a plugin mutex
held elsewhere would never be released. That was tested and rejected:

    user_presets  (also fork-wrapped)   60 ms   ->  fine
    ping_bind     (fork-wrapped, new)   6011 ms ->  times out

so the fork pattern itself is sound for those calls. What differs is that `ping_bind` is a live network
call whose session state lives in the parent; the forked child starts from a copied, stale view and the
request does not complete. The early-startup commands work because nothing has connected yet.

## What to do instead (not done here)

A deadline for a network call needs to interrupt the call, not relocate it: either a thread with a
cancellation flag, or a non-blocking socket with a timeout at the transport. Forking converts a slow call
into a hung one, which is strictly worse than the problem it was meant to fix.

## State left behind

    main            03db2de still contains the patch - reverted by this document, not by a code change yet
    202 b3d-adm     rolled back to the 310336-byte binary, ping_bind back to 1195-1366 ms returning -5
    healthz         200 throughout; acceptance ALL PASS after rollback

The rollback was done by swapping the host file behind the container's single-file bind mount - write a
new file, rename over it, restart - because writing in place returns ETXTBSY from the running process.