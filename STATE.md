# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 21:45 CST

## MILESTONE 141: the seed document described code that had been fixed, and the fix is the interesting part

`docs/SEED-SESSION.md` showed this as the current implementation:

```cpp
if (seed && *seed && access(dir, F_OK) != 0) {   // does not exist
```

The code actually does:

```cpp
bool fresh = true;
DIR *d = opendir(dir);
if (d) { while (struct dirent *e = readdir(d)) {
    if (e->d_name[0] != '.') { fresh = false; break; } }
    closedir(d); }
if (fresh) { ... }                                // is empty
```

**The difference is not cosmetic.** `access(dir, F_OK)` asks "does this path exist". The
agents volume is mounted and `seq` restarts at 1 on every boot, so on the second start
every session number already had a directory — the check said "exists", the code skipped
seeding, and **every session after the first restart would start signed out** while
logging nothing alarming.

That fix was made earlier; the document kept the old snippet. Now it shows the real code
and explains why the test changed.

### Verified in production, before trusting either version

```
grep -c "seeded from" agentd.log   ->  0
B3D_AGENT_SEED in container env    ->  not set
```

So seeding has **never run** in the live deployment. The four test scripts under
`deploy/dev/test-seed*.sh` exercised it with synthetic directories, not a real signed-in
one. That is the honest state: the mechanism is implemented and syntax-checked, and has
never been exercised against a genuine BambuStudio config directory.

### Which matters for the objective

Sign-in route A ("reuse a desktop sign-in directory") is the recommended one, and it is
the least tested. What would test it: a `~/.config/BambuStudio` from a signed-in desktop
install. That is a human step, like the account itself.

## Defect count: 40

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable |
| full GUI, native HTML | wizard, plater, preview, slice |
| slicing works | 152 layers, 1.22 m, 10m37s |
| end-to-end UI script | reproducible |
| acceptance baseline | 16 owned symbols missing; target 0 |
| swap path reviewed | candidate first, 8 paths, atomic rename |
| official closed plugin (server) | done, ticket callback verified |
| multi-account isolation | measured |
| low memory | 64.4 MiB idle |
| **seed route** | implemented, **never run against a real sign-in** |
| CI -> wasm bundle | run 47714180209 in progress (~71 min) |
| **GUI drives the cloud path** | waiting on the bundle |

## Next Action
Wait for the bundle.

## BLOCKED
A real ticket, a real account, or a signed-in desktop config directory. Any one of the
three would let sign-in be exercised for real.