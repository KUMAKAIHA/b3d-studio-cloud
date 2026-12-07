# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 02:35 CST (sign-in solved — measured end to end)

## The one thing that was blocking sign-in is now solved

The account on the desktop BambuStudio at `~/AppData/Roaming/BambuStudio` turned out
to be a **complete, reusable sign-in**, and the closed-source plugin accepts it:

| Probe | Seeded session | Control (no seed) |
|---|---|---|
| `user_login` event at init | **`0 1`** (plugin: login ok) | none |
| `is_login` | **`1`** | `0` |
| `get_user_id` | **`682368263`** | empty |
| `connect_server` -> `server_connected` | **`1`** | `0` |
| `get_user_print_info` | **rc=0, HTTP 200**, 2 real printers | `-11 0` |
| `get_user_tasks` | **`{"total":137,...}`** | `-1 SSL ...` |

Real devices returned by the official plugin, over the official cloud:

```
03919D542107920  Alan的玩具制造器        A1     online  access_code 61320565
20P9BJ5C1601172  Alan的智造中心          X2D    online  access_code 0f7db4a0
```

The credential is the **768-byte `BambuNetworkEngine.conf`** in that directory (opaque
AES blob; first 16 bytes identical to the 32-byte template every blank session gets).
`docs/SEED-EVIDENCE.md` used to end with "no signed-in directory has ever been seen
here" — that question is now answered: **yes, it is file-backed and it transfers.**

## The second bug this exposed: the plugin's TLS had no trust root

`libbambu_networking.so` statically links curl/OpenSSL and does not consult the system
store. Every HTTPS call failed with

```
SSL peer certificate or SSH remote key was not OK   (rc=-1, http=0)
```

while `curl` **in the same container** reached `bambulab.cn` with `ssl_verify=0`.
Client certs were ruled out first (both pairs, including the desktop's, behave the same;
the `slicer_base64.cer` on disk expired 2022-07-13 and the desktop uses it happily, so it
is not a TLS client cert at all). The fix is two env vars:

```
SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt
CURL_CA_BUNDLE=/etc/ssl/certs/ca-certificates.crt
```

MQTT was never affected (`server_connected=1` both ways), which is exactly why this
looked like "Bambu rejects the ticket" for so long. **`http=0` in a plugin error means the
request never left the box — it is not an upstream rejection.** The old note "坏 ticket
4.29 秒被拓竹拒绝" was a misread; the measured call now takes 28 s and is a timeout.

## Done and verified

| Capability | Evidence |
|---|---|
| GUI renders | 37 canvases, browser-measured |
| Slicing | 152 layers / 1.22 m / 3.69 g / 10m37s |
| Cloud plugin runs | agentd dlopen, 61 hooked symbols |
| **Signed in, no browser** | seed -> is_login=1, user_id=682368263 |
| **Cloud REST works** | user_tasks 137 items, print_info HTTP 200 |
| **Bound printers visible** | 2 devices with access codes |
| Multi-account isolation | fork+COW, per-session dir/process |
| Low memory | 52 MB idle, 479 MB at 8 concurrent |

## Changed in this session

- `deploy/entrypoint.sh` — sets `SSL_CERT_FILE`/`CURL_CA_BUNDLE` (the actual fix), and
  honours `/var/lib/b3d/preseed` as `B3D_AGENT_SEED` (the seed was documented in
  docker-compose.yml but **never plumbed through the entrypoint**).
- `STATE.md` — this file.

Not yet built/rolled into an image, and not yet on 211.

## Still open

1. **Build + deploy.** `9c16f13` (printer-link overlay) has **never had a wasm.yml run**
   — only docker.yml, which failed. The wasm run in flight is `1930b89`, which predates
   that fix, so it will still fail the third-party-URL acceptance. Dispatch wasm.yml on
   the current HEAD before verifying anything.
2. **Verify on 202, not 211**: no `helper-downloads`, `build_login_info` present, login
   chip visible, 37 canvases.
3. **The GUI still will not show the signed-in state on its own** until
   `bambu_network_build_login_info` is wired into the page path
   (`g_login_info` is filled from the ticket flow only — see `cmd == "login_info"`).
   With the seed there is no ticket, so agentd must answer `login_info` from
   `get_my_profile` on a seeded session too. That is the remaining code change.
4. `get_user_nickname` must stay **absent** from the exported table (exporting it
   crashes the wasm at startup). Acceptance: `grep -c` = 0.

## Verification commands

```bash
# seeded session, one persistent socket (NOT one socket per command — each new
# connection forks a fresh session, which is why server_connected always read 0)
ssh -i ./.secrets/forxshell -p 22022 root@192.168.100.202 'sh -s' < tmp-e2e.sh
```

Correct acceptance for a session: `is_login=1`, `user_id` non-empty,
`server_connected=1`, `print_info` starts with `0\t200`, `user_tasks` has `total`.
