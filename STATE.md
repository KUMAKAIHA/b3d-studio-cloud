# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-09 09:10 CST

## MILESTONE 155: what "isolation" actually rests on, and what it does not

The objective says 多账号隔离. Worth being precise about what has been measured versus what
that phrase implies.

## Measured

| Claim | Evidence |
|---|---|
| each session gets its own directory | opening sessions created s000072, s000073, s000074 in turn; contents (`log/`, one 32-byte conf) appeared only in the new one |
| each session gets its own process | `fork()` per connection; eight concurrent websockets produced ten `b3d-agentd` processes |
| the plugin is told its directory before it writes | `set_config_dir` runs before `init_log`, certs, callbacks and `start` (`agentd.cpp:375`) |
| memory returns to baseline after use | 52 MB idle, 479 MB at eight sessions, 52 MB after closing |

## Not directly measured, and what it would take

| Implied by 隔离 | Status |
|---|---|
| one account cannot see another account's printers | **follows from the design, not from a test** — the plugin state lives in the per-session directory, and a forked child cannot read another child's memory |
| two signed-in sessions coexist | **never observed** — no signed-in session has existed here yet |

The first row is a sound inference from the memory model (separate address spaces after
`fork`), but it is still an inference. The second is simply untested: everything measured so
far happened with every session signed out.

## The gap that makes this matter

Isolation between unauthenticated sessions is easy — they hold nothing. The question that
counts is whether two **signed-in** sessions stay separate, and that cannot be shown without
two real accounts. That is the same blocker as everything else on the login path.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable |
| full GUI, native HTML | wizard, plater, preview, slice |
| slicing works | 152 layers, 1.22 m, 10m37s |
| end-to-end UI script | reproducible, portable |
| official closed plugin (server) | done, re-verified |
| **multi-account isolation** | **mechanism measured; two signed-in sessions not observed** |
| low memory over 1.5 h | 1 process, 52 MB, unchanged |
| first-load payload | 163 MB, cached 30 days immutable |
| acceptance gate | symbol count, parse cross-checked |
| CI -> Docker image | green, hash asserted, gzip proven |
| CI -> wasm bundle | run started 00:34Z, ~20 min of ~90 |
| **GUI drives the cloud path** | waiting on the bundle |

## Next Action
Wait for the wasm run (~02:04Z).

## BLOCKED
A real ticket or a real account — and for the isolation claim specifically, two accounts.