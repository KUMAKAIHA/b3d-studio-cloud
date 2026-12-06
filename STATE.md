# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 15:20 CST

## MILESTONE 46: the release now refuses to publish a bundle with no pages

The previous runs kept producing bundles without `resources/` because the packaging
step printed a **warning** and carried on. A warning that scrolls past at minute 50
is the same as no check at all.

```sh
set -euo pipefail
...
[ -d site/resources/web ] || { echo "ERROR: resources/web missing" >&2; exit 1; }
test "$(ls site/resources/web | wc -l)" -ge 10 || { echo "ERROR: too few web pages" >&2; exit 1; }
```

Verified the source path the workflow reads is the one the build writes:

```
$ ls -d /opt/b3dwork/bgui/resources && du -sh ...
/opt/b3dwork/bgui/resources
274M
```

and the workflow copies `$RUNNER_TEMP/w/bgui/resources` — same tree.

## Two stale builds cancelled this round

| Run | sha | Why |
|---|---|---|
| 47699226827 | 14fc2a0 | before the resources fix — would ship an empty-pages bundle |
| 47701196651 | 8456677 | before the packaging guard |
| **47701277429** | **bf1de89** | has resources + alias + 404 fix + guard |

Each cancel cost seconds; each completion would have cost 50 minutes and produced
an unusable artefact.

## Defect count: 15

build plumbing 5 · wasm/page integration 5 · server runtime 2 · static serving 2 ·
release gate 1

## Objective status

| Requirement | Status | Evidence |
|---|---|---|
| web BambuStudio on 211 | done | 13/13 app pages 200, app shell 200 |
| official source transpiled | done | wasm GUI, 37 canvases |
| official closed plugin (server) | done | 10 commands, plugin's own values |
| multi-account isolation | done | separate process/dir/log, ~7 MB PSS |
| low memory | done | idle reaped, back to 65 MiB |
| CI -> Docker image | done | ghcr image live on 8140 |
| mount-free delivery | done | anonymous volume only |
| login transport + state | done | unix socket, /reset, verified |
| app's own pages served | done | all 13 verified |
| GUI drives the cloud path | waiting | run 47701277429 |

## Next
Run 47701277429 -> Release (must contain resources or it fails) ->
`switch-to-release.sh` -> UI probe.

## Blocked
Human sign-in; sign-in page behind Cloudflare.
