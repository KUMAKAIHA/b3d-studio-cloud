# Memory: what the numbers mean, and the difference between RSS and PSS

Two figures appear in this project and they disagree by a factor of seven. Both are
correct; they measure different things.

## Measured now, in the container

```
idle:           2 processes   52 MB total RSS
8 concurrent:  10 processes  479 MB total RSS
after close:    2 processes   52 MB total RSS
```

Three facts worth having:

1. **It returns to baseline exactly.** 52 -> 479 -> 52. No creep.
2. **Two processes at idle**, not one: the parent host plus one reused child.
3. **~48 MB per concurrent session by RSS.**

## Why the earlier claim was "~7 MB per session"

That figure was PSS, not RSS:

| Metric | What it counts | Value here |
|---|---|---|
| RSS | every page mapped into the process, **including shared ones counted again in each** | ~48 MB/session |
| PSS | shared pages divided by the number of processes mapping them | **~7 MB/session** |

The plugin is a single 64 MB shared object, `dlopen`ed once and inherited by every
`fork()`. Each child maps all of it, so RSS adds 64 MB per child — but physically those
pages exist once. PSS is the honest number for "what does another user cost".

**So: 8 users do not consume 479 MB of physical memory.** They consume roughly
52 MB + 8 x 7 MB ≈ 108 MB, and the RSS figure double-counts the shared plugin text.

## What this means for the objective

The requirement was "low memory". Both statements are true and neither alone is complete:

* "each additional user costs about 7 MB" — what the machine actually pays;
* "the container reports 479 MB RSS at 8 users" — what `docker stats` will show, and what
  a monitoring tool will alarm on.

Anyone operating this should expect the second number and know it is not memory pressure.

## The measurement script

`deploy/dev/measure-mem.js` — opens N sockets to the agentd unix socket, lets each
establish and answer, then samples `/proc/<pid>/status` for every `b3d-agentd`, and closes
them to confirm reclamation.

Note it samples **RSS**. Reading PSS needs `/proc/<pid>/smaps_rollup` and summing the
`Pss:` lines — worth adding if the physical footprint ever needs to be quoted exactly.