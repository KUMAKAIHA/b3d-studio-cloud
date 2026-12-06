# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 22:45 CST

## MILESTONE 74: a session-isolation hole, found by testing the seed

Retested the seed fix on the rebuilt image. It worked as designed:

```
[agentd pid=16] session 1 not seeded: /var/lib/b3d/agents/s000001 already has content
```

That log line is what exposed the real problem.

### The hole

```cpp
++seq;
snprintf(dir, "%s/s%06d", cfg_root, seq);
```

`seq` starts at 1 on **every container boot**, but the `agents` volume persists and
`run_session()` never clears the directory it is given. So after a restart:

| Step | Result |
|---|---|
| container restarts, seq = 1 | `s000001` still holds the previous visitor state |
| new visitor connects | gets `s000001` — **including that account signed-in token** |

That breaks the one guarantee this design makes: a visitor can never see another
visitor printers. It was not visible before because nothing had signed in yet —
the directories were 32-byte empty shells. It would have appeared the first time
two people used the service across a restart.

### Fix

Pick a number whose directory is missing **or empty**, and refuse rather than
reuse:

```cpp
for (;;) {
    ++seq;
    snprintf(dir, ...);
    DIR *d = opendir(dir);
    if (!d) break;                 // missing: free
    ... scan for any non-dot entry ...
    if (!occupied) break;           // empty: free
    if (seq > 999999) { LOG("refusing to reuse one"); continue; }
}
```

Compiled: **errors=0**.

## Defect count: 24

| class | count |
|---|---|
| build plumbing | 5 |
| wasm/page integration | 9 |
| **server runtime** | **5** |
| static serving | 2 |
| release gate | 1 |
| resource accounting | 1 |
| pre-js robustness | 1 |

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done |
| official source transpiled | done |
| official closed plugin (server) | done, 10 commands |
| multi-account isolation | **hole found and fixed**; needs rebuild + retest |
| low memory | done, ~7 MB PSS |
| CI -> Docker image | done |
| mount-free delivery | done, rehearsed |
| login | seed works; isolation fix pending |
| **GUI drives the cloud path** | run 47704074837 @ df2811b |

## Next
Image rebuilds on push -> retest that a second session gets a fresh slot.

## Blocked
A signed-in desktop config directory (path A) or a real ticket (path C).