# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 15:15 CST

## MILESTONE 122: the acceptance script was being run from the wrong machine

Ten rounds went into "SSH key not accessible" on a script that runs fine. The cause was
not the key:

```
accept-b3dcloud.sh line 9   KEY="C:/Users/.../.secrets/forxshell"
accept-b3dcloud.sh line 12  ssh -i "$KEY" root@192.168.100.211 "bash -s" <<REMOTE
```

**The script contains its own SSH wrapper.** It is designed to be run from this Windows
side, reaching into 211. I was executing it *on* 211, so it tried to ssh from 211 to 211
using a key path that only exists here. The error was accurate and I misread it ten
times.

The tell I kept ignoring: `ssh ... "echo PROBE"` succeeded while
`ssh ... "bash /opt/accept-b3dcloud.sh"` failed. The difference was never the key — it
was that the second command re-entered ssh from the far side.

### Run correctly, it works

```
=== 1. the wasm carries the cloud stub ===
  FAIL  b3d_cloud symbols (got 0, want >0)
=== 2. the page bridge is in the emitted js ===
  FAIL  B3DCloud defined (got 0, want >0)
=== 3. the bridge targets the cloud socket ===
  FAIL  socket path present (got 0, want >0)
=== 4. login bridge served with notices ===
  PASS  login bridge notices (2)
=== 5. the socket actually upgrades and answers ===
    upgraded: True
    has 02.09.02.: True
    has reply type: True
  PASS  /cloud upgrade + reply

VERDICT: NOT-READY (3 failed, 2 passed)
```

CHECK 5 is new this round: it speaks websocket instead of grepping for "/cloud". On the
current stock bundle that check **passes** — the transport works today; what is missing
is the page-side bridge and the patched stub, which is exactly CHECK 1-3.

### What went wrong in my process

| Symptom | My interpretation | Reality |
|---|---|---|
| identity file not accessible | key path mangled | the key is not on 211, where I was running |
| echo works, bash fails | quoting | the script re-enters ssh |

Ten attempts changed quotes, prefixes, `cygpath`, `MSYS_NO_PATHCONV`. None could have
worked, because the problem was never the invocation. **Repeating a variation of the
same command is not a different experiment** — reading the script would have shown the
wrapper in one look.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable |
| official source transpiled | done |
| official closed plugin (server) | done |
| multi-account isolation | done |
| low memory | 64.4 MiB idle |
| CI -> Docker image | green |
| acceptance script | fixed to check the protocol, and now run correctly: NOT-READY 3/2 |
| CI -> wasm bundle | Build ~68 min |
| **GUI drives the cloud path** | needs CHECK 1-3 to pass, i.e. the patched bundle |

## Next Action
Wait for the bundle. Run this same script and expect 5/5 and READY.

## BLOCKED
Real account sign-in; one human file-pick for slicing.