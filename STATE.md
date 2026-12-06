# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 22:20 CST

## MILESTONE 73: the seed never applied, and the test is why I know

Wrote a test with a synthetic seed and a marker file, ran it, and got
`marker=none` for every session with no `seeded` line in the log.

### Root cause

```cpp
if (seed && *seed && access(dir, F_OK) != 0)   // "does not exist"
```

The `agents` volume is mounted and `seq` restarts at 1 on every container start,
so `s000001` ... `s000008` **already existed**. `access` returned 0, the condition
was false, and seeding was skipped for every session — including brand-new ones,
because their numbers had been used before.

The condition that actually means "a new session" is **an empty directory**:

```cpp
bool fresh = true;
DIR *d = opendir(dir);
if (d) { while (struct dirent *e = readdir(d))
           if (e->d_name[0] != '.') { fresh = false; break; }
         closedir(d); }
```

Now it also logs the negative case (`not seeded: <dir> already has content`), so a
future failure is visible instead of silent.

Compiled: `g++ -fsyntax-only` -> **errors=0** (needed `#include <dirent.h>`).

### What this says about the earlier claim

Last round I wrote that `B3D_AGENT_SEED` was "deployed and verified in the binary".
That was true and it was not enough: the string was in the binary, the variable was
in the process environment, and **the feature still did nothing**. Finding that
required running it with a marker file rather than inspecting it.

## Defect count: 23

| class | count |
|---|---|
| build plumbing | 5 |
| wasm/page integration | 9 |
| server runtime | 4 |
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
| multi-account isolation | done, 4 concurrent sessions |
| low memory | done, ~7 MB PSS |
| CI -> Docker image | done |
| mount-free delivery | done, rehearsed |
| login | seed fixed, needs image rebuild |
| **GUI drives the cloud path** | run 47704074837 @ df2811b |

## Next
1. Image rebuilds on push; retest the seed with a marker.
2. Wasm Release -> switch-to-release.sh -> accept-b3dcloud.sh must print READY.

## Blocked
A signed-in desktop config directory (path A) or a real ticket (path C).