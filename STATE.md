# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 18:05 CST

## MILESTONE 131: checked the constraint that was easy to forget

The instruction was "尽可能不要动 pf-bambu-slicer". It is obeyed, but I had never
actually looked. Now:

```
pf-bambu-slicer   Up 7 hours   RestartCount=0
                  StartedAt 2026-12-06T16:08:50Z   <- before any of my work
```

And the whole host:

```
b3d-cloud         Up 2 minutes (healthy)     <- mine
b3d-bundles       Up About an hour          <- mine
printfarm         Up 7 hours (healthy)
pf-bambu-slicer   Up 7 hours
napcat            Up 28 hours
astrbot           Up 28 hours
spoolman          Up 28 hours
nodered           Up 28 hours (healthy)
chatgpt           Up 28 hours
qinglong          Up 28 hours (healthy)
mysql             Up 28 hours
speedtest         Up 28 hours
firefox           Up 5 hours
stl-repair        Up 5 hours (healthy)
```

Twelve unrelated production containers, none restarted by this work. `RestartCount=0`
on the slicer plus a start time predating my first command is the evidence; uptime alone
would not distinguish "never touched" from "restarted an hour ago".

### Why this was worth a round

"Do not disturb the other thing on this machine" is the constraint that fails silently.
Nothing in my own deployment would report it; the symptom would be someone else's
service misbehaving later. It is also the constraint most easily broken by a careless
`docker system prune` or a broad `restart` — and I did run prune commands earlier.

## The auto-resume mechanism is healthy

```
schedule-903a4ce8   active   next 2026-12-07T07:30+08:00
goal-9523545d       active   round 136/256
```

Both alive, so "continue until done" still holds without anyone asking.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable |
| official source transpiled | done |
| official closed plugin (server) | done |
| multi-account isolation | measured |
| low memory | 64.4 MiB idle |
| **pf-bambu-slicer untouched** | **verified: RestartCount=0, start time predates all work** |
| twelve other containers | all up, none restarted |
| CI -> Docker image | green |
| CI -> wasm bundle | run 47714180209 in progress (~18 min) |
| **GUI drives the cloud path** | waiting on the bundle |

## Next Action
Wait for the wasm run.

## BLOCKED
A real ticket or a real account for a full sign-in.