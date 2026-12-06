# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 21:45 CST

## MILESTONE 71: the line protocol could be corrupted by plugin payloads

`agentd` talks to the gateway one record per line, tab separated:

```cpp
void send_event(const std::string& name, const std::string& payload)
{ send_raw("-\t" + name + "\t" + payload + "\n"); }
```

Nothing escaped the payload. But printer messages are **JSON from MQTT**, and JSON can
contain newlines (pretty-printed, or inside a string value). One newline splits one
record into two, and every record after it is parsed **misaligned** — replies matched
to the wrong ids, events attached to the wrong names.

Fixed on both sides:

| Side | Change |
|---|---|
| `agentd` | `wire()` escapes `\n`, `\r`, `\t` in every field of `send_ok`/`send_err`/`send_event` |
| `gateway.mjs` | `unesc()` decodes them before forwarding to the browser |
| `login.mjs` | same decode, since it reads the same line protocol |

Escaping without a matching decode would have replaced the bug with literal `\n`
text in the UI, so the three changes are one unit.

Compiled: `g++ -fsyntax-only` -> **errors=0**. JS syntax checked.

### Why this one is worth the effort

It is a **latent** bug: it only fires when a payload contains a delimiter, which is
rare for the short control messages exercised so far and common for real printer
traffic. It would appear as "sometimes the printer status is wrong" — the hardest
kind of report to act on.

## Defect count: 22

| class | count |
|---|---|
| build plumbing | 5 |
| wasm/page integration | 9 |
| server runtime | 3 |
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
| CI -> Docker image | done; escaping fix needs a rebuild |
| mount-free delivery | done, rehearsed |
| login | `B3D_AGENT_SEED` live in the image |
| **GUI drives the cloud path** | run 47704074837 @ df2811b |

## Next
1. Rebuild the image (gateway + agentd changed).
2. Wasm Release -> `TAR=<asset> bash /opt/switch-to-release.sh`.

## Blocked
A signed-in desktop config directory (path A) or a real ticket (path C).
