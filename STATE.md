# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 04:45 CST

## MILESTONE 90: the wizard advanced to the printer picker, and the "empty thumbnails" explained

After 同意 the wizard moved on to 选择打印机, listing the real catalogue:

```
Bambu Lab X1 Carbon   Bambu Lab X1     Bambu Lab X1E    Bambu Lab P1P
Bambu Lab P1S         Bambu Lab A1 mini Bambu Lab A1     Bambu Lab H2D
```

So the wizard has at least five working steps, all driven by real clicks: 开始 →
region → terms → **printer picker**.

### The thumbnails looked blank — investigated rather than assumed

The picker showed empty image boxes. Reading the access log for 404s:

```
/bambu/resources/web/guide/21/undefined/system/Qidi/Qidi X-Smart 3_cover.png
/bambu/resources/web/guide/21/undefined/system/Prusa/Prusa MK3S_cover.png
```

Two things there:

| Observation | Meaning |
|---|---|
| the brand is Qidi / Prusa | **third-party** machine covers, not Bambu |
| the path says `undefined` | the app has no vendor root resolved, so it builds a bogus path |

Both are the app offering its full multi-brand catalogue inside a Bambu-only
deployment. Checking the ones that matter:

```
/bambu/resources/images/printer_thumbnail_p1s_png.png   200
/bambu/resources/images/BambuStudio_128px.png           200
no 404 path contains "bambu"
```

**So Bambu thumbnails are served; only third-party covers 404**, which is what an
instance that only speaks to Bambu printers should look like.

### A 404 I caused myself

`/bambu/resources/web/guide/21/1/index.html` returned 404 with user-agent `curl/7.81.0`
— that was my own probe guessing a path, not the app. Worth noting because it would
have been easy to "fix" a non-problem.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done — five wizard steps, printer catalogue rendering |
| official source transpiled | done |
| official closed plugin (server) | done, 10 core commands |
| multi-account isolation | done, deployed |
| low memory | done, 66 MiB idle |
| CI -> Docker image | done |
| mount-free delivery | done, rehearsed |
| login | flow reaches the printer step; ticket shape verified |
| **GUI drives the cloud path** | wasm run 47706049726 @ 97713d0 |

## Next
Bundle Release -> switch-to-release.sh -> accept-b3dcloud.sh must print READY.

## Blocked
A real account, for the final sign-in.