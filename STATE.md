# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 07:10 CST

## MILESTONE 96: eight concurrent sessions measured, and a false alarm corrected

### The measurement

```
baseline                mem=72.88MiB  children=1

8 concurrent sessions
  handshakes            9, 12, 20-26 ms   (all accepted, 8 open)
  during                mem=85.08MiB  children=9
  HTTP under load       200 in 4.9 / 6.6 / 4.9 ms
```

Read as:

| Observation | Meaning |
|---|---|
| handshakes 9–26 ms | the gateway is not the bottleneck at this level |
| +1.5 MB per session | eight users cost about 12 MB |
| HTTP stays under 7 ms | the web UI is unaffected by cloud sessions |

### The false alarm, and why it mattered

Twenty seconds after the load, `children` was **9** and memory had risen to 88.86 MiB.
That reads like a leak. Watched for three minutes instead of concluding:

```
  t=+0s    children=1  mem=73.95MiB
  t=+20s   children=1  mem=73.95MiB
  t=+60s   children=1  mem=73.94MiB
  t=+120s  children=1  mem=73.95MiB
  t=+180s  children=1  mem=73.95MiB
```

By the time the second measurement ran, all eight had already been reaped — the "9"
was a mid-reap snapshot, not a steady state. Memory settled at 73.95 MiB, close to the
72.88 baseline.

**This is the second time this exact mistake was one step away** (the first was
`agentd 1 -> 9` after sequential connects). The lesson is consistent: for a system
with a reaper, a single sample right after a burst is the worst possible moment to
measure. Take the reading twice, minutes apart.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done |
| official source transpiled | done |
| official closed plugin (server) | done, 10 core commands |
| multi-account isolation | done, deployed |
| low memory | done — 8 concurrent users cost ~12 MB, settles back |
| CI -> Docker image | done, self-pruning deploys |
| mount-free delivery | done, rehearsed |
| documentation | accepted against itself, 16/16 |
| login | flow reaches the printer step; ticket message verified |
| **GUI drives the cloud path** | wasm run 47706049726 @ 97713d0 |

## Next Action
Wasm Release -> `switch-to-release.sh` -> `accept-b3dcloud.sh` must print READY.

## BLOCKED
Real account sign-in, and one human file-pick to exercise slicing.