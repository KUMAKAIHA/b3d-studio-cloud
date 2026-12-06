# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 06:20 CST

## MILESTONE 94: the session pruner, proven safe before being trusted

Implementing this had one real hazard: deleting a directory a live session is using.
So the script has two independent guards and was dry-run first:

```
guard 1  only dirs whose newest file is older than the cutoff
         (a live session keeps appending its log, so it can never look stale)
guard 2  never remove the highest-numbered slot
         (the allocator only moves forward, so that is where a new session lands)
```

### Dry-run results inside the container

```
slots present: 21, highest s000021

cutoff 0 days (aggressive - everything idle counts as stale)
  would remove s000015 .. s000020
  keep s000021 (highest slot, allocator will resume here)
  cutoff=0d removed=20 kept=1

cutoff 7 days (the intended setting)
  keep s000021 (highest slot)
  cutoff=7d removed=0 kept=21

slots present after both dry-runs: 21    <- nothing was touched
```

Three things this shows:

| Property | Evidence |
|---|---|
| it can delete when it should | 0-day run selected 20 |
| it refuses the slot in use | s000021 kept in both runs |
| dry-run really is dry | count unchanged at 21 |

The 7-day run removing nothing is the correct answer today, because every directory
here is hours old.

## Why it stays dry-run-only for now

Wiring it into the entrypoint is a one-line change, but the failure mode is losing a
visitor session mid-use, and the benefit today is 636 KB. The script is committed and
tested; enabling it is a decision for when the accumulation actually matters, and the
numbers in SESSION-DIRS.md are the baseline to judge that against.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done |
| official source transpiled | done |
| official closed plugin (server) | done, 10 core commands |
| multi-account isolation | done, deployed, verified with live sessions |
| low memory | done — 30 connections left memory unchanged at 71.71 MiB |
| CI -> Docker image | done, auto-built; deploys now self-prune images |
| mount-free delivery | done, rehearsed |
| session dirs | measured; pruner written and proven, not yet enabled |
| login | flow reaches the printer step; ticket shape verified |
| **GUI drives the cloud path** | wasm run 47706049726 @ 97713d0 |

## Next Action
Wasm Release -> `switch-to-release.sh` -> `accept-b3dcloud.sh` must print READY.

## BLOCKED
Real account sign-in, and one human file-pick to exercise slicing.