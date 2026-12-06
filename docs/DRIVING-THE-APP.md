# Driving the app: commands beat coordinates

Two ways to make the Application do something from outside, both measured.

## 1. Screen coordinates (works, fragile)

```js
Input.dispatchMouseEvent  mousePressed   x=1470 y=47
Input.dispatchMouseEvent  mouseReleased  x=1470 y=47
```

The slice button highlighted green and its tooltip appeared, so the event reached the
widget. But:

* the coordinates depend on window size, device pixel ratio and layout;
* there is no way to know what was hit without taking a screenshot;
* the same click on an empty plate does nothing, which looks identical to a failed click.

## 2. The app's own command channel (better)

`GUI_App.cpp` handles these from any page frame:

```cpp
homepage_newproject   -> request_open_project("<new>")
homepage_openproject  -> request_open_project({})       // opens the file dialog
homepage_openrecentfile -> request_open_project(path)
open_project          -> request_open_project(project_id)
```

`login.js` sends exactly these (`SendWXMessage`), so this is the app's normal path, not
a bypass. Measured:

```
  homepage_newproject -> {"sent":true,"frame":2}
  canvases: {"n":36,"biggest":1589120}
```

The plater opened, and the screenshot matches the one reached by clicking. Canvas count
went 35 -> 36.

**This is the route to use.** No coordinates, no screenshot needed to confirm the click
was aimed correctly, and it works at any window size.

## How to send one

From the page, into any visible frame that has `wx`:

```js
for (var [k, v] of Module.wxwvViews) {
  var w = v.frame.contentWindow;
  if (v.frame.style.display === "none") continue;
  if (!w || !w.wx) continue;
  w.wx.postMessage(JSON.stringify({sequence_id: 1, command: "homepage_newproject"}));
  break;
}
```

Note the user-gesture requirement does **not** apply here: `wx.postMessage` is not the
file picker, so no activation is needed.

## What still needs a human

`homepage_openproject` calls `wxFileDialog::ShowModal()` -> `wxpage_fd_pick`, which needs
transient user activation to call `input.click()`. That is the one remaining manual step.
Loading a file without a gesture would have to go through MEMFS directly (write to
`/tmp/bamboo_model`, then ask the app to open that path) — not attempted yet.