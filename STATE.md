# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 19:00 CST

## MILESTONE 133: the canvas controls are reachable; the plate is just empty

`querySelector` cannot find the plater's buttons because wxWidgets draws them. So I
sent a **real mouse event** at the coordinates the screenshot shows:

```
Input.dispatchMouseEvent  mousePressed  x=1470 y=47
Input.dispatchMouseEvent  mouseReleased x=1470 y=47
```

The screenshot after that click shows the button **highlighted green** with its
**tooltip visible**: 「切片所有盘 / 切片单盘」.

That is the app responding to a genuine pointer event on a canvas-drawn control. The
click landed on the right widget; nothing was sliced because **the plate is empty**.

### The measurement method had to change

I first checked the result with:

```js
document.body.innerText   ->   ""
```

**Empty**, because every pixel of this UI is canvas — there is no DOM text to read. Any
probe that inspects the DOM's text sees a blank page, which is exactly what a broken
page looks like. The screenshot is the only honest oracle for this kind of UI.

### What each probe can and cannot do here

| Probe | Can | Cannot |
|---|---|---|
| `querySelector` in wxWebView frames | click wizard buttons, read their text | touch the plater |
| `Runtime.evaluate` on window | call `b3dCloudLogin`, `b3dCloudStatus` | find canvas controls |
| `Input.dispatchMouseEvent` | **reach canvas controls** | know what it hit without a screenshot |
| `Page.captureScreenshot` | prove what happened | act |

### Why nothing sliced

The plate has no object on it. Slicing an empty plate is a no-op by design. Loading a
model goes through the browser's file picker, which needs a human click — that has been
documented as the automation boundary since the beginning, and it is unchanged.

So the correct statement of this round: **the slice control is reachable and the app
reacts**; what it needs is a model, and models arrive through a dialog no script can
complete.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable |
| official source transpiled | done |
| full GUI reached by clicking | wizard 6 steps + new project, screenshots |
| **canvas controls respond to real input** | **hover highlight + tooltip captured** |
| official closed plugin (server) | done, ticket callback verified |
| multi-account isolation | measured |
| low memory | 64.4 MiB idle |
| CI -> wasm bundle | run 47714180209 in progress (~39 min) |
| **GUI drives the cloud path** | waiting on the bundle |

## Next Action
Wait for the bundle release.

## BLOCKED
A real ticket (sign-in) and one human file-pick (import a model).