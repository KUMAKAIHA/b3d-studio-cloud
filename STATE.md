# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 12:50 CST

## MILESTONE 113: three risks in the never-run steps, checked; one was real

Package and Publish have never executed. Went through them looking for the failure I
could rule out before it happens.

### 1. Working directory — safe

`Build` contains `cd slicers`, so I checked whether `Package` inherits that directory.
In GitHub Actions each `run:` is a separate shell, and `working-directory` appears
**0 times** in the workflow. So every step starts at the repo root, and the relative
paths in Package (`ours/deploy/b3d-login-bridge.js`, `site/`, `site.tar.gz`) resolve
correctly. No change needed.

### 2. Publish permissions — already correct

```
permissions:
  contents: write
```

`gh release create` has what it needs.

### 3. Release tag — a real collision risk, fixed

```sh
TAG="wasm-$(date +%Y%m%d-%H%M%S)"     # second resolution
```

`gh release create` fails on an existing tag. A re-run inside the same second — which
happens when a workflow is retried immediately — would have failed on something
entirely unrelated to the build. Now:

```sh
TAG="wasm-$(date +%Y%m%d-%H%M%S)-${GITHUB_SHA::7}"
```

Unique per commit regardless of timing, and each release names the commit it came from.

### Honest summary of the state

| Step | Ever run to completion |
|---|---|
| Overlay | yes |
| Build | **no** (running now, 56+ min) |
| Package | **no** — inputs verified, three residual risks named |
| Publish | **no** — permissions correct, tag fixed |

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, healthy (stock bundle) |
| official source transpiled | done |
| official closed plugin (server) | done |
| multi-account isolation | done |
| low memory | done |
| CI -> Docker image | green |
| CI -> wasm bundle | never completed; Package/Publish risks checked |
| login | flow reaches the printer step |
| **GUI drives the cloud path** | Build ~56 min, still running |

## Next Action
Wait. If Publish fails, the reason will be something other than a duplicate tag.

## BLOCKED
Real account sign-in; one human file-pick for slicing.