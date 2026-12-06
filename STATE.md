# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 16:05 CST

## MILESTONE 125: the build failed because my patch left two adjacent quotes

`Build` reported success but its log contains:

```
FAILED: bambustudio.html
```

and `Package` then failed on the missing file:

```
cp: cannot stat '.../bgui/bambustudio.html': No such file or directory
```

The link command shows why:

```
--pre-js /w/.../lan-printer-link.js"" --pre-js /w/.../b3d-cloud.js"" --pre-js /w/.../script-door.js
                                 ^^                                  ^^
```

**Two adjacent quotes.** `cmake-sync-patch.py` matched `--pre-js ...lan-printer-link.js`
but stopped before the closing quote, so the inserted text landed *inside* the existing
quoted argument. em++ saw a malformed argument list and failed to link.

### Fix

```python
pat = re.compile(r"(--pre-js [^\s\"]*" + re.escape(LINK_JS_TAIL) + r"\")")   # + closing quote
```

Verified on the real CMakeLists:

```
lan-printer-link.js" "SHELL:--pre-js .../b3d-cloud.js" "SHELL:--pre-js .../script-door.js
```

Three separate arguments, each with its own quotes.

### Two failures that compounded

| Failure | Effect |
|---|---|
| the stray quotes | link failed; no html produced |
| `bash build.sh ... \| tail -200` swallowed the exit code | the step still said **success** |

The second is why a broken build looked green and `Package` took the blame. I had already
fixed that in milestone 114 — but that commit landed **after** this run started, so this
run used the old code. The two fixes now cover each other: bad argument fails loudly, and
the log keeps the first error.

### A note on my earlier verification

Milestone 112 checked the packaging paths against a build output on the 202 host and found
all six present. That was a **stale** tree, built before this regex change. It gave me
false confidence about `bambustudio.html` — the file existed there because that build had
not been run with the broken patch.

## Defect count: 37

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable |
| official source transpiled | done |
| official closed plugin (server) | done |
| multi-account isolation | done |
| low memory | 64.4 MiB idle |
| CI -> Docker image | green |
| CI -> wasm bundle | Build ran 78 min, failed at link on my patch; fixed |
| login | mechanism analysed; in-app path impossible by construction |
| **GUI drives the cloud path** | needs a new run with the corrected patch |

## Next Action
Re-trigger wasm.yml on this commit. Build should now link, and Package should find its six files.

## BLOCKED
Real account sign-in; one human file-pick for slicing.