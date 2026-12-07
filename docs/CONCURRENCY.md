# Six tabs at once: what failed was the client, not the server

Loading six app tabs concurrently gave:

```
tab 0: canvases=2     tab 3: canvases=0
tab 1: canvases=1     tab 4: canvases=0
tab 2: canvases=2     tab 5: canvases=0
```

Half the tabs never finished booting, and the nginx log showed the reason:

```
GET /bambustudio.data  200  12,591,104    (the file is 149 MB compressed)
GET /bambustudio.wasm  200  15,736,850    (the file is  21 MB compressed)
```

Status 200 with a partial byte count — the transfers were **interrupted**, not refused.

## Isolated the side

Six parallel `curl` downloads of the same file, no browser:

```
job 1: 200 387,562,393 bytes 1.92 s
job 2: 200 387,562,393 bytes 1.97 s
job 3: 200 387,562,393 bytes 1.92 s
job 4: 200 387,562,393 bytes 1.84 s
job 5: 200 387,562,393 bytes 1.88 s
job 6: 200 387,562,393 bytes 1.96 s
```

**All six complete, 2.3 GB total, under two seconds each.** The server has no limit that
matters here.

## So the constraint is the browser

Six headless tabs in one Chrome process, each pulling 163 MB, each then spawning a wasm
runtime with pthreads. The ones that finished were the ones that got their bytes; the others
were cut off mid-transfer.

This is an artefact of the test, not of the deployment:

| Realistic | Not realistic |
|---|---|
| several users, each in their own browser | one browser downloading 6 x 163 MB at once |
| a second visit served from cache | six cold first-visits sharing one connection pool |

## What this does NOT excuse

It does mean a single browser cannot usefully open several cold tabs at once — worth knowing,
and worth stating in the docs, because someone will try it. The fix on their side is a reload
after the first tab has finished.

## And what it confirms

The earlier isolation tests stand: each session still gets its own directory and process when
sessions do establish. What failed here was establishing them, not separating them.