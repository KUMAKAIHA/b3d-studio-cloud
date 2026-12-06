# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 12:00 CST

## MILESTONE 33: eighth defect — cloud commands went to the printer helper

`page_send()` in the C++ stub did:

```cpp
MAIN_THREAD_EM_ASM({ B3DLan.send(UTF8ToString($0)); }, msg.c_str());
```

and every cloud call used it:

```cpp
page_send(json{{"op","cloud"},{"id",id},{"cmd",cmd},{"payload",payload}}.dump());
```

`B3DLan` is the **printer helper on the home network**. Posting a `"cloud"` op
there means the message is handed to a service that does not know the op, and it
is dropped. Every cloud request would have timed out with no error anywhere in
the logs.

Fix: a separate `cloud_page_send()` targeting `B3DCloud`, plus a `relay` form in
`B3DCloud.send` that forwards the whole `<id>\t<cmd>\t<payload>` line so the reply
id matches the waiter the wasm side is holding.

```cpp
void cloud_page_send(const std::string &msg)
{
    MAIN_THREAD_EM_ASM({ if (window.B3DCloud) B3DCloud.send({ cmd: "relay", payload: UTF8ToString($0) }); },
                       msg.c_str());
}
```

## Eight defects, one root pattern

| # | Defect | Failure mode |
|---|---|---|
| 1 | pre-`extern "C"` tree | 0 cloud symbols |
| 2 | js copied, no `--pre-js` | no `B3DCloud` |
| 3 | no `LINK_DEPENDS` | edits never relink |
| 4 | heredoc ate `${...}` | patch no-ops, exit 0 |
| 5 | edited a temp copy | ALL-PASS, file unchanged |
| 6 | `Module._fn()` vs `wxCall` | events never arrive |
| 7 | hand-rolled UTF-8 marshalling | leak / double free |
| 8 | cloud ops sent to `B3DLan` | requests silently dropped |

1–5 are build-plumbing, 6–8 are integration-contract. **Every one of 6–8 was found
by reading the adjacent file rather than by a failing run**, because the failure
mode is "nothing happens", which no assertion catches unless you assert on the
right layer.

## Runs

| Run | sha | Why cancelled |
|---|---|---|
| 47698865839 | 25a1f55 | string marshalling |
| 47698977776 | dddb20d | cloud ops went to B3DLan |
| **47699104172** | **bd5ce84** | building, eight fixes in |

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done |
| official source transpiled | done |
| official closed plugin (server) | done, 10 commands |
| multi-account isolation | done |
| low memory | done |
| CI -> Docker image | done |
| mount-free delivery | done |
| GUI drives the cloud path | waiting on run 47699104172 |

## Next
Release -> `switch-to-release.sh` -> re-run the UI probe; the
`can not find function bambu_network_*` lines must be gone and a cloud call must
return the plugin's answer through the app's own NetworkAgent.

## Blocked
Human sign-in; sign-in page behind Cloudflare (docs/LOGIN.md).
