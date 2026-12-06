# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 23:20 CST

## MILESTONE 76: gateway stress test, and a reaping question answered

The gateway is a hand-rolled RFC6455 implementation, so it got exercised rather
than trusted:

```
8 sequential connect/close cycles (like reloading a tab)
  successful upgrades: 8/8

4 concurrent upgrades
  {0: 101, 1: 101, 2: 101, 3: 101}

nginx errors during all of it: 0
app afterwards: healthz=200
```

### The number that looked wrong

Right after the 8 cycles, `agentd` was **9** — which reads like a leak. It was a
sampling artefact: children live briefly after their socket closes. Measured
properly over time:

```
5 sessions opened and closed
  t=+0s    agentd=6
  t=+15s   agentd=1      <- reaped
  t=+30s   agentd=1
  t=+60s   agentd=1
  t=+120s  agentd=1

memory: 79.36 MiB -> 66.39 MiB
live children after: one (the parent)
```

So: connections create a child, closing it frees the child within ~15 s, and the
container settles back to its 65 MiB baseline.

### Worth recording as a method note

I nearly wrote "agentd grows 1 -> 9 and does not come back", which would have been
a false alarm about a component that works. The difference between that and the
truth was **waiting 15 seconds and measuring again**. A single sample after a burst
of connections is not evidence of a leak.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done |
| official source transpiled | done |
| official closed plugin (server) | done, 10 commands |
| multi-account isolation | done, verified with two live sessions |
| low memory | done: 66 MiB idle, no leak after 12 connections |
| CI -> Docker image | done, auto-built on push |
| mount-free delivery | done, rehearsed |
| login | seed works; A needs a real desktop session |
| **GUI drives the cloud path** | run 47704074837 @ df2811b |

## Next
Wasm Release -> switch-to-release.sh -> accept-b3dcloud.sh must print READY.

## Blocked
A signed-in desktop config directory (path A) or a real ticket (path C).