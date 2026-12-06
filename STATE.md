# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 11:35 CST

## MILESTONE 108: acceptance required two of the four files the bundle ships

`wasm.yml` packages four files for the app to load:

```
site/index.html
site/bambustudio.js
site/bambustudio.wasm
site/bambustudio.data
```

`accept-release.sh` hard-failed on only two of them: `bambustudio.wasm` and
`bambustudio.js`. A bundle missing `.data` or `index.html` would have passed the file
gate and failed later, in the browser, as a blank page.

Now all four are required. Verified against the rollback bundle:

```
=== unpack ===
  wasm 64009438 bytes
  js   1204282 bytes

=== 1..3 patched stub / bridge ===          FAIL  (stock bundle, expected)
=== 4   b3d_lan_incoming export ===         PASS
=== 5   resources/web: 16 pages

rc=2
```

The file gate passed; the cloud gate correctly refused. That is the intended split:
a complete-but-stock bundle is NOT READY, not a broken file list.

### The general shape of this one

The packaging step and the acceptance step are two descriptions of the same artefact,
and they had drifted: four files produced, two required. Nothing compared them, so the
gap was invisible. Now the acceptance list matches the packaging list, and the comment
in the script says where to look if one changes.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, healthy |
| official source transpiled | done |
| official closed plugin (server) | done |
| multi-account isolation | done |
| low memory | done |
| CI -> Docker image | green; smoke test asserts what the image owns |
| acceptance of a bundle | now requires everything the bundle ships |
| login | flow reaches the printer step |
| **GUI drives the cloud path** | wasm Build ~52 min, still running |

## Next Action
Wait for the wasm Release; then `switch-to-release.sh` and `accept-b3dcloud.sh`.

## BLOCKED
Real account sign-in; one human file-pick for slicing.