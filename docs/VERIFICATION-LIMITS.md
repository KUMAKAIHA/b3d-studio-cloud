# What can be verified automatically in this UI, and what cannot

> **Correction (milestone 150).** This file proposed `m_networking_compatible=1` as the
> acceptance signal. **That is wrong**: `GUI_App.cpp:2236` sets it true whenever the first
> eight characters of the plugin version match the app's own, and it reads `1` on a stock
> bundle that is missing 84 functions. The gate is the **missing-symbol count**
> (`deploy/assert-stub-coverage.mjs`): 84 on a stock bundle, far fewer once the stub is
> linked. Everything below about reading the console is still correct — the level filter
> default of `warning` hid the line until `?log=info` was used.


Four attempts to detect a successful slice without a human looking at a screenshot all
failed. The reasons are different and each is worth knowing, because the next person will
try the same four things.

## The four that do not work

| Attempt | Result | Why |
|---|---|---|
| look for a `.gcode` in MEMFS | only the app's own assets | the slice result stays in memory until exported |
| `document.body.innerText` | `""` | the entire UI is canvas; there is no DOM text |
| decode the screenshot, sample tab pixels | `0,0,0` everywhere | the base64 image is not decodable inside a cross-origin isolated page without CORS work |
| `canvas.getContext("2d").getImageData` | `no 2d ctx` | **the plate is drawn with WebGL** |

The last one is the root of the third: a WebGL canvas does not keep its drawing buffer, so
there are no pixels to read after the frame is presented.

## What does work, in order of reliability

### 1. Screenshots, judged by a human (or by an image model)

`Page.captureScreenshot` returns the composited page, including WebGL output. That is why
every claim about the plater in this project is backed by a PNG rather than a number.

The slice result is unambiguous when seen:

```
切片结果   耗材丝 1.22 m   3.69 g     换料次数 0   成本 0.06
时间预估   模型打印时间 10m37s        总时间 19m34s
layer slider  152
```

### 2. The app's own console output

The application prints decisions it makes. These are readable from CDP and are emitted by
the program, not inferred:

```
m_networking_compatible=0/1                          (GUI_App.cpp:2247)
get_network_function  can not find function bambu_network_*   (NetworkAgent.cpp:655)
```

**This is the best signal for the plugin question**, and is what the final acceptance
should use rather than any string grep.

### 3. MEMFS contents

Reliable for inputs (the model is there, 1309 bytes) and not for outputs.

## So the shape of an automated acceptance is

```
drive:    wx.postMessage commands + class-selector clicks + mouse events
observe:  screenshots (saved for review) + console lines (asserted)
assert:   m_networking_compatible=1, and no "can not find function bambu_network_"
```

Everything else is a proxy that has already misled once.