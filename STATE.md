# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 18:45 CST

## MILESTONE 132: the plater is reached by clicking, and it is the real one

After the wizard, clicking `div.Menu_Btn.Btn_Green` (x=1218, w=164) opened a project and
the workspace appeared. The screenshot is the evidence, and it shows:

```
tabs              准备 / 预览 / 设备 / 校准
printer           Bambu Lab A1, 纹理PEI 打印板, 同步信息
nozzle            直径 0.4  流量 标准
filament          1  PLA Basic
process           0.20mm Standard @BBL A1
quality           层高 0.2  首层层高 0.2  混合子层
seam              接缝位置 对齐
advanced          顶面单层墙 顶面
canvas            35 canvases, the main one 1196x888
top right         切片单盘 (green)  打印单盘
```

That is the desktop layout: full parameter tree on the left, a rendered textured PEI
plate with axes in the middle, the modelling toolbar across the top.

### The click almost worked several times

| attempt | what was clicked | result |
|---|---|---|
| text match, any element | `打开项目 创建一个新项目` wrapper, x=1086 | nothing |
| text match + width<420 | same wrapper, it is 358 wide | nothing |
| `div.Menu_Btn.Btn_Green` | the button itself, x=1218, w=164 | **project opened** |

Two failures came from the same mistake seen at two sizes: **the wrapper div contains
the button's text**, so a text search finds the wrapper first. The fix was to stop
searching by text and select the class the app uses.

### What this establishes about the objective

| Requirement | Status |
|---|---|
| native HTML, not streaming | it is the app rendering into 35 canvases in the page |
| official source transpiled | the UI, strings and behaviour are the official ones |
| real GUI, not a mock | printer, filament, process and parameter names all match desktop |

The remaining gap is only the cloud plugin path in the **browser** — the server side of
it has been exercised separately (agentd answers, ticket callback works).

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable |
| official source transpiled | done |
| **full GUI reached by clicking** | **wizard 6 steps + new project, screenshot** |
| official closed plugin (server) | done, ticket callback verified |
| multi-account isolation | measured: separate dirs and processes |
| low memory | 64.4 MiB idle |
| CI -> Docker image | green |
| CI -> wasm bundle | run 47714180209 in progress (~36 min) |
| **GUI drives the cloud path** | waiting on the bundle |

## Next Action
Load the served test model into the plater and slice it, if the UI exposes a route.

## BLOCKED
A real ticket or a real account for a full sign-in.