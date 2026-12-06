# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 13:20 CST

## MILESTONE 115: found the real expected duration — and it is hours, not an hour

`build.sh` line 6 says it plainly:

```
# Needs Docker, git, curl, unzip and about 40 GB free in <work dir>.
# Takes about an hour on 24 cores.
```

The workflow runs on `ubuntu-latest`: **4 cores**. Twenty-four to four is a six-fold
slowdown, so the honest expectation is **5–6 hours**, not 50 minutes.

```
run started        21:47
Build step         21:48
elapsed now        58 min
expected           5–6 h on 4 cores
job timeout        350 min        <- 5 h 50 m
```

### What that reframes

Every round where I described the build as "overdue at 56 minutes" was measuring it
against a number I had invented. The number in the script is an hour **on 24 cores**;
I had been holding a 4-core job to a 24-core budget.

More worrying: the job timeout is **350 minutes = 5 h 50 m**, which is close to the
lower end of the estimate. If this run is slow, it may be killed by timeout rather
than fail — and a timeout produces no useful error.

### The risks that follow, named

| Risk | Consequence |
|---|---|
| 4 cores, 1-hour-on-24-cores build | may exceed the 350-minute job timeout |
| "about 40 GB" work dir | `Free disk space` frees some; `df -h /` is printed but not asserted |
| several `git clone`s | a slow or failing fetch is silent for a long time |

I am not going to change the timeout or the runner mid-run — that would cancel the
build that has never once completed. Recorded so the next decision is informed.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, healthy (stock bundle) |
| official source transpiled | done |
| official closed plugin (server) | done |
| multi-account isolation | done |
| low memory | done |
| CI -> Docker image | green |
| CI -> wasm bundle | in Build; honest ETA 5–6 h, timeout 5 h 50 m |
| login | flow reaches the printer step |
| **GUI drives the cloud path** | Build 58 min of perhaps 300+ |

## Next Action
Wait, and stop calling it overdue. If it hits the 350-minute limit, the fix is a
larger runner or a cached toolchain, not a retry.

## BLOCKED
Real account sign-in; one human file-pick for slicing.