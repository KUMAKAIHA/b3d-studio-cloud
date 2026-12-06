# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 10:05 CST

## MILESTONE 26: the patch now has a test matrix, not a happy path

Five CI defects came from trusting a step's own success message. So
`cmake-sync-patch.py` is now exercised on every branch before CI spends 50 minutes
on it. `deploy/patch-selftest.sh` against a real `CMakeLists.txt`:

```
=== A. clean file: should patch and write back ===
  PASS  rc (0)      PASS  before (0)      PASS  after (2)
=== B. idempotent: run twice ===
  PASS  rc (0)      PASS  no duplication (2)
=== C. dry-run must not touch the file ===
  PASS  rc (0)      PASS  unchanged (0)
=== D. malformed input: must fail loudly, not ALL-PASS ===
  PASS  rc (1)      PASS  untouched (0)
=== E. the exact CI follow-up must succeed on a patched file ===
  PASS  grep -q (0)

RESULT: ALL-PASS
```

Case D matters most: a file with no known marker must exit **1**, not print
ALL-PASS. That is the exact class of bug that produced defects 4 and 5.

Case E is the workflow's own next line — if that grep fails, the job fails, which
is how defect 5 was caught.

## Six defects, all silent by default

| # | Defect | How it hid | Caught by |
|---|---|---|---|
| 1 | pre-`extern "C"` tree | 0 cloud symbols | head_sha vs fix commit |
| 2 | js copied, no `--pre-js` | page has no `B3DCloud` | reading CMakeLists |
| 3 | no `LINK_DEPENDS` | edits never relink | reading the comment beside it |
| 4 | heredoc ate `${...}` | patch no-ops, exit 0 | dry-run contradiction |
| 5 | edited a temp copy | ALL-PASS, file unchanged | workflow's own grep |
| 6 | *(preventive)* no test matrix | would hide 4 & 5 again | added this round |

## Runs

| Run | sha | Result |
|---|---|---|
| 47697872372 | f2e7690 | failed at overlay (defect 5 caught by its own grep) |
| **47698062110** | **f3d68b9** | **building** — patch verified by the matrix |

## Current production

```
b3d-cloud  Up (healthy)
/  200   /bambustudio.wasm  200   /cloud-login/status  200   /healthz  200
mounts: bind container-agents, bind tls, bind www   <- www goes away on the switch
```

## Next
Run `47698062110` -> Release -> `bash /opt/switch-to-release.sh`:
acceptance must print READY, then it starts the new container on 8142, verifies
it, and only then replaces production.

## Blocked
Human sign-in.
