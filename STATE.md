# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 12:35 CST

## MILESTONE 35: threading suspicion checked and dismissed with evidence

I suspected a deadlock: `cloud_call()` runs on a worker thread, and its
`cloud_page_send()` uses `MAIN_THREAD_EM_ASM`; if the main thread were blocked
waiting for that call, both would hang.

Checked instead of assuming:

```cpp
// lan_printer_agent.cpp, send_file() — the official print path
// "Worker thread (PrintJob / SendJob)."
const int id = g_next_id++;
auto      w  = open_waiter(id);
json      req{...};
MAIN_THREAD_EM_ASM({ B3DLan.sendFile(...); }, req.dump().c_str(), ...);
json r = next_answer(w, 15000);
```

The official code uses the identical shape on a worker thread. `MAIN_THREAD_EM_ASM`
marshals onto the main thread rather than requiring it to be free, so this is the
supported pattern. **No change needed** — and now it is written down instead of
being re-litigated every few rounds.

## The bridge contract is now a document, not folklore

`docs/BRIDGE-CONTRACT.md` records eight points, each tied to either a defect or a
measurement:

1. `stringToNewUTF8` + `Module.wxCall` + `Module._free` (defects 6, 7)
2. `MAIN_THREAD_EM_ASM` is safe from worker threads (verified against the official
   print path)
3. reply id must be a JSON number (defect 9)
4. relayed replies need an explicit hand-back (defect 10)
5. cloud ops go to `B3DCloud`, printer ops to `B3DLan` (defect 8)
6. `b3d_cloud_*` is dlsym-reached, absent from exports — the acceptance check
   must count binary strings, not exports
7. the CI patch must touch the real `CMakeLists.txt` and verify on disk
   (defects 4, 5)
8. acceptance must check three layers, not one (defect 2)

Anything found later gets appended here rather than rediscovered.

## Ten defects, still zero silent ones in the pipeline

| class | count | found by |
|---|---|---|
| build plumbing (1–5) | 5 | asserting on artefacts |
| integration contract (6–10) | 5 | reading the other side of a boundary |

## Runs

| Run | sha | State |
|---|---|---|
| 47699226827 | 14fc2a0 | building, ten fixes in |

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done |
| official source transpiled | done |
| official closed plugin (server) | done |
| multi-account isolation | done |
| low memory | done |
| CI -> Docker image | done |
| mount-free delivery | done |
| GUI drives the cloud path | waiting on the build |

## Next
Release -> `switch-to-release.sh` -> UI probe.

## Blocked
Human sign-in; sign-in page behind Cloudflare.
