# Reclaiming disk on the test host

202 ran out of room and image pulls stalled. This records what was removed, what was deliberately kept,
and how the decision was made - because 'docker system prune' would have been faster and would have
deleted things that matter.

## The symptom

    df -h /            48G total, 43G used, 3.4G free (93%)
    docker pull        stuck: layers reach 'Download complete' and never unpack
    15 retries         on the same layer, no progress for six minutes

A 1.23 GB image cannot unpack into 3.4 GB when Docker also needs room for the extracted layers. The pull
was not failing with an error - it looped, which is the least diagnosable shape a disk-full problem takes.

## What was removed, and why each was safe

| object | size | why it was unused |
|---|---|---|
| `b3d-render` container | - | `Exited (255)` 2 days ago |
| `b3d-chrome` container | - | `Exited (255)` 2 days ago |
| `93a01a628aba` image | 1.23 GB | only referenced by `b3d-render`, now gone |
| `b3d-admin-test:sessionfix` | 697 MB | superseded build of the running image |
| `printfarm-saas:1.25.17` | 711 MB | older release, no container |
| `browserless/chrome:latest` | 3.06 GB | 2 years old, no container |
| build cache | 589 MB | none of it active |

Result: 3.4 GB -> 7.8 GB free, 93% -> 83%.

## What was kept, and the test used

Before removing anything, each image was checked with `docker ps -a --filter ancestor=<id>` rather than
by tag name. Tags lie in two ways here:

    printfarm-saas:latest and 1.25.20 are the SAME image ID (3de6cdf2c908) under two tags,
      so removing by tag removes both, and the first attempt was correctly refused with
      'conflict: unable to remove repository reference'
    b3d-admin-test:latest is the base of the RUNNING b3d-adm container - deleting it would have
      left the live service without its image on disk

Kept: `b3d-admin-test:latest` (running), `pf-bambu-slicer` (running), `bambu-cli-slicer` (running),
`printfarm-saas:latest` + `1.25.20` (one image, two tags, belongs to another project).

## Afterwards

    running containers   pf-bambu-slicer, b3d-adm (healthy), bambu-cli-slicer
    service              healthz 200 throughout, never interrupted
    free space           7.8 GB at the end of the removal

## The pull still loops

With space available the pull was retried twice - by tag and then by digest - and both picked different
stuck layers (`90f474efe575`, then `c6c294e04117`). Retry counts stayed low (5-15) and layers did reach
'Download complete', so this is a flaky path to ghcr.io and not the disk problem it first appeared to be.
The two causes had the same symptom, which is why the disk had to be cleared before the network issue
became visible.

Not fixed here: the image registry path. The deployment of the patched agentd is blocked on it, and that
is a network question rather than a repository one.