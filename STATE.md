# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 19:50 CST

## MILESTONE 135: the cube sliced — 152 layers, 1.22 m of filament, 10m37s

After loading the model into MEMFS, one click on the slice button produced this:

```
tab                 预览 (switched automatically from 准备)
thumbnail           the cube
切片结果              耗材丝 1.22 m   3.69 g
                    换料次数 0
                    成本 0.06
时间预估              准备与延时摄影时间 6m15s + 2m41s
                    模型打印时间 10m37s
                    总时间 19m34s
layer slider        152 layers
right edge          0.20  |  100 / 20.00
```

That is a computed toolpath, not a placeholder: the app produced a real gcode plan with
filament length, mass, cost and time based on the 0.20 mm profile against a 20 mm cube.

### Why I nearly called it a failure

My check looked for a `.gcode` file in MEMFS and found only the app's own assets
(`ams_unload.gcode`, calibration `.3mf`s). So the first conclusion was "nothing happened".

**Wrong check.** The slice result lives in memory until it is exported; there is no file
to find. The screenshot was the correct oracle, and the numbers on it are unambiguous.

This is the third time in this project that the measurement, not the thing being
measured, was what failed:

| round | check that lied | truth |
|---|---|---|
| 142 | `document.body.innerText` -> `""` | the whole UI is canvas; no DOM text exists |
| 145 | looked for a `.gcode` file | slice results stay in memory until export |
| 124 | posted on `window.postMessage` | the app listens on `wx` inside frames |

### So the full chain is now demonstrated

```
load the app           -> wizard, 6 clicks
open a project         -> homepage_newproject
load a model           -> MEMFS write + homepage_open_recentfile
slice it               -> click the slice button
read the result        -> 152 layers, 1.22 m, 10m37s
```

Every step except sign-in needs nothing but HTTP and a script.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable |
| official source transpiled | done |
| full GUI, native HTML | wizard, plater, preview — all screenshots |
| **slicing works** | **152 layers, 1.22 m, 10m37s, screenshot** |
| official closed plugin (server) | done, ticket callback verified |
| multi-account isolation | measured |
| low memory | 64.4 MiB idle |
| CI -> wasm bundle | run 47714180209 in progress (~51 min) |
| **GUI drives the cloud path** | waiting on the bundle |

## Next Action
Wait for the bundle. Then switch, accept, and read the app's own plugin verdict
(`m_networking_compatible`, and whether `can not find function bambu_network_*` stops).

## BLOCKED
A real ticket or a real account for sign-in. That is the only one left.