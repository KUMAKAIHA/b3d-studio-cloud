# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 01:25 CST

## MILESTONE 81: audited every reply parser, and got a fix wrong before getting it right

## Audit result: the reply direction is fine

Fourteen `cloud_call` sites, all using `atoi()` on replies. Checked each against
`agentd`’s actual output — those commands answer with a bare integer via
`send_ok(id, std::to_string(rc))`, so `atoi` is correct. No defect there.

`proto::split(payload, '\t', 4)` for `send_message` keeps a tab-containing JSON in
`p[1]` because splitting stops at `max_parts - 1`. Also correct.

## Defect 29, and my first fix was wrong

**First attempt**: escape every field gateway sends to agentd, mirroring what agentd
does in the reply direction. That was wrong, and I caught it by reading the receive
side:

```cpp
auto parts = proto::split(line, '\t', 3);   // id, cmd, payload
```

The payload is the **last** field, so tabs inside it are already safe. Escaping them
would have delivered literal `\t` text into every JSON payload — turning a
non-problem into a real one.

**Correct fix**: sanitise only the fields that can shift, and only characters that
can break a record:

```js
const rid = String(msg.id ?? Date.now()).replace(/[\t\r\n]/g, '');
const cmd = String(msg.cmd ?? '').replace(/[\t\r\n]/g, '');
// payload keeps its tabs; raw newlines become spaces so one record stays one line
toAgent(rid + '\t' + cmd + '\t' + payload.replace(/[\r\n]/g, ' '));
```

### The lesson worth keeping

I nearly committed an escaping scheme by symmetry ("agentd escapes, so gateway
should too") without checking the receiving split. Symmetry is not a specification.
Reading the other side caught it in minutes — which is the same habit that found
nine of the earlier defects.

## Defect count: 29

| class | count |
|---|---|
| build plumbing | 5 |
| wasm/page integration | 13 |
| server runtime | 6 |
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
| multi-account isolation | done, deployed |
| low memory | done, 66 MiB idle |
| CI -> Docker image | done |
| mount-free delivery | done, rehearsed |
| login | bind-ticket added, reply formats strict |
| **GUI drives the cloud path** | wasm run on 97713d0 |

## Next
Bundle Release -> switch-to-release.sh -> accept-b3dcloud.sh must print READY.

## Blocked
A real ticket or a signed-in desktop config directory.