# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 10:00 CST

## MILESTONE 103: incident closed — production and the published tag both good

```
production        Up (healthy), RestartCount=0
:latest           GOOD - valid nginx config
pre-flight gates  at lines 59 (nginx) and 61 (boot); docker rm at line 61+ is AFTER them
syntax            bash -n on the host: SYNTAX-OK
```

### The pre-flight, verified on the machine it runs on

A guard written on one machine and run on another is a guess. Checked on 211:

```
=== syntax check with the host bash ===
  SYNTAX-OK
=== does it contain both pre-flight gates? ===
  nginx gate: 1     boot gate: 1     refusal msg: 1
=== the gates appear BEFORE docker rm -f of production ===
  gate at line 59, rm at line 61
  PASS: validation comes first
=== production untouched ===
  Up (healthy)
```

That line-number check is the whole point: the guard is only worth having if it runs
before the destructive step, and "it is in the file" does not establish that.

### What the incident changed permanently

| Before | After |
|---|---|
| deploy deleted, then discovered | deploy validates, then replaces |
| `nginx -t` trusted from a bare `docker run` | run with the real tls/agents mounts |
| `:latest` assumed to match production | checked independently |

The third row is the subtle one: production was healthy for several rounds while the
published tag was broken. **"The service works" and "the artefact works" are separate
claims**, and I had been treating the first as evidence of the second.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | restored, stable, `RestartCount=0` |
| official source transpiled | done |
| official closed plugin (server) | done, `version -> 02.09.02.50` |
| multi-account isolation | done, verified with live sessions |
| low memory | done, 8 concurrent users ~12 MB |
| CI -> Docker image | done; tag validity now checked |
| mount-free delivery | done, rehearsed |
| documentation | accepted against itself, 16/16 |
| login | flow reaches the printer step |
| **GUI drives the cloud path** | wasm run 47706049726 @ 97713d0 |

## Next Action
Deploy `:latest` (now GOOD) through the new pre-flight, then wait for the wasm Release.

## BLOCKED
Real account sign-in; one human file-pick for slicing.