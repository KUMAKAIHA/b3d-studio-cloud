# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 20:00 CST

## MILESTONE 65: audited the whole class, found the one I missed

Defect 19 was "return success, do nothing". Rather than fixing that one setter, I
listed every `extern "C"` cloud entry point and looked for the same shape:

```
grep 'extern "C"' lan_printer_agent.cpp | grep -i cloud
```

Found **one more** of the identical bug:

```cpp
b3d_cloud_set_server_err_fn  { if (g_cloud) ...; return 0; }   <- line 523
```

That is the 8th setter; last round I fixed the other seven and walked past this one.
Now every setter uses `ensure_cloud()`; verified:

```
any remaining "if (g_cloud)" in setters?  ->  none
```

### The two no-ops, now labelled

`b3d_cloud_ok0` / `ok1` return 0 unconditionally and are mapped to:

| bambu_network_* | Why a no-op is correct |
|---|---|
| `enable_multi_machine` | a UI preference the page already handles |
| `set_user_selected_machine` | selection state the app tracks itself |

Their names say "ok" rather than pretending to be handlers, and a comment now says
so explicitly. A no-op that is *documented* is honest; one that looks like a handler
is a trap for the next reader.

## The pattern this round targeted

Three separate defects now come from one shape: **a function that reports success
without doing the work.**

| # | Where | How it lied |
|---|---|---|
| 14 | nginx `try_files` | 200 with the app shell for missing files |
| 18 | pre-js `catch {}` | event dropped, no log |
| 19 | callback setters | returns 0, stores nothing |

Searching for the *shape* rather than the instance is what found #20.

## Defect count: 20

| class | count |
|---|---|
| build plumbing | 5 |
| wasm/page integration | 8 |
| server runtime | 2 |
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
| login | path A tooling verifies state |
| **GUI drives the cloud path** | run 47701277429, Build in progress |

## Next
Release -> `TAR=<asset> bash /opt/switch-to-release.sh`.

## Blocked
Human sign-in.
