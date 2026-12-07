# The app's own verdict on the plugin — how to read it, and the baseline

> **Correction (milestone 150).** This file proposed `m_networking_compatible=1` as the
> acceptance signal. **That is wrong**: `GUI_App.cpp:2236` sets it true whenever the first
> eight characters of the plugin version match the app's own, and it reads `1` on a stock
> bundle that is missing 84 functions. The gate is the **missing-symbol count**
> (`deploy/assert-stub-coverage.mjs`): 84 on a stock bundle, far fewer once the stub is
> linked. Everything below about reading the console is still correct — the level filter
> default of `warning` hid the line until `?log=info` was used.


## Two ways the application states whether the cloud plugin is usable

### 1. The compatibility flag

```cpp
GUI_App.cpp:2247
bool GUI_App::is_compatibility_version() {
    BOOST_LOG_TRIVIAL(info) << boost::format("m_networking_compatible=%1%") % m_networking_compatible;
    return m_networking_compatible;
}
```

It logs `m_networking_compatible=0/1` every time it is asked, and the guide page gets
the same value as `network_plugin_compability` (`WebGuideDialog.cpp:1472`).

**This is the application saying whether it believes it can reach the cloud** — not an
outside probe. It is the strongest single signal available.

### 2. The missing-symbol log

When a cloud function is looked up and absent:

```
[NetworkAgent.cpp:655 get_network_function] can not find function bambu_network_get_hms_snapshot
```

One line per missing symbol, emitted as the app asks for it. With the stock bundle these
appear for every cloud function the UI touches.

## Baseline, measured 2026-12-08 on the stock bundle

```
get_network_function  can not find function bambu_network_get_hms_snapshot
                      can not find function bambu_network_sync_ams_filaments
                      can not find function bambu_network_sync_slot_mappings
                      can not find function bambu_network_get_soft_match_pending
                      can not find function bambu_network_post_soft_match_pending
                      can not find function bambu_network_post_device_region
                      can not find function bambu_network_get_minors_decisions
                      can not find function bambu_network_get_child_registration_key
```

That is the state the patched bundle has to change.

## How to check after deploying a release

| Signal | Stock bundle | Patched bundle should |
|---|---|---|
| `m_networking_compatible=` in console | `0` | `1` |
| `can not find function bambu_network_*` | present | **absent** for the patched stubs |
| `strings bambustudio.wasm` for `b3d_cloud` | 0 | > 0 |

The middle row is the one that matters: those lines are emitted **by the application**,
so their absence means the app found the symbols. Everything else is a proxy for this.

## What cannot be read from the page

`m_ProfileJson` in `WebGuideDialog` is a C++ member; the JS probe that looked for it on
each frame's `window` found nothing (`found: []`). The value is passed into the page as
data, not exposed as a global. So read the console, not the page.