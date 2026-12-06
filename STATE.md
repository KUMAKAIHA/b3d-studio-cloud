# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 09:55 CST

## MILESTONE 25: acceptance gate proven; patch script write-back fixed

### The acceptance gate actually refuses bad bundles

Ran the switch against the bundle currently in `/opt/b3d/site-cache` (the stock
one) to test the guard, not the happy path:

```
=== 1. acceptance on the bundle ===
  size: 64009438 bytes  (stock build was 64,009,438)
  b3d_cloud symbols: 0
REFUSING: bundle not ready

=== production still up? ===
b3d-cloud Up 13 minutes (healthy)
prod=200
```

A wrong bundle cannot reach production. That is the point of the gate.

### Fifth CI defect: the patch edited a temp copy

`cmake-sync-patch.py` did:

```python
tmp = tempfile.mkdtemp()
dst = pathlib.Path(tmp) / "CMakeLists.txt"
shutil.copy(src, dst)
s = dst.read_text()      # ...and never wrote back to src
```

It printed ALL-PASS, exited 0, and left the real `CMakeLists.txt` untouched. The
workflow's next line was `grep -c 'b3d-cloud.js' "$CM"`, which found 0 matches and
**exited 1** — which is why the step failed.

So the failure was real and useful: the guard (a `grep` after the patch) caught a
patch that silently did nothing.

Fix: edit the real file, write it, then **read it back** and fail if the marker is
absent. Verified on a real copy:

```
PASS  pre-js injected
PASS  LINK_DEPENDS injected
wrote 39211 bytes to /tmp/CM2.txt
RESULT: ALL-PASS
rc=0
--- does the FILE have it now? ---
2
```

## Five defects, all silent-by-default

| # | Defect | How it hid |
|---|---|---|
| 1 | pre-`extern "C"` tree | 0 cloud symbols |
| 2 | js copied, no `--pre-js` | page has no `B3DCloud` |
| 3 | no `LINK_DEPENDS` | edits never relink |
| 4 | heredoc ate `${...}` | patch no-ops, exit 0 |
| 5 | edited a temp copy | ALL-PASS, file unchanged |

Each was caught by asserting on the artefact rather than trusting the step's own
success message.

## Runs

| Run | sha | Result |
|---|---|---|
| 47693779409 | bd857ea | cancelled (no extern "C") |
| 47697498313 | 5247039 | cancelled (no --pre-js) |
| 47697631195 | 0156900 | cancelled (no LINK_DEPENDS) |
| 47697743314 | 680a3de | cancelled (untested patch) |
| 47697872372 | f2e7690 | **failed** at overlay — grep caught the temp-copy bug |
| **47698062110** | **f3d68b9** | in progress |

## Next
Run `47698062110` -> Release -> `switch-to-release.sh` (acceptance + swap).

## Blocked
Human sign-in.
