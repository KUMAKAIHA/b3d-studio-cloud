# First-run wizard / preset sync

## Symptom
The workspace renders, the tabs respond, presets are resolved (64 compatible
printers, 265 processes, 2247 filaments) — but the status panel and the
配置向导 dialog both sit on `Downloading...` forever.

## Where the text comes from
`StatusPanel.cpp:5385` and `:5394` set `_L("Downloading...")` while the
system-preset sync thread runs.

## What starts that sync
`GUI_App.cpp:1548`:
```cpp
bool sys_preset = app_config->get("sync_system_preset") == "true";
this->preset_updater->sync(http_url, language, network_ver, sys_preset ? preset_bundle : nullptr);
```
`sync_system_preset` is an official preference (Preferences.cpp:1591/2170) that
defaults to on. Behind an isolated host the request never completes.

## Two legitimate ways out
1. **Give the page a working route to Bambu's resource API** (a proxy that
   forwards `/v1/iot-service/api/slicer/resource` to `api.bambulab.com`). This is
   the honest fix: the sync then really does complete.
2. **Set the official preference off** before first paint, so nothing is fetched.

Option 1 is preferred because it also unblocks the cloud plugin path later.

## Unrelated but found in the same run
- `wxwebview-sw.js` was missing from the deploy dir -> ServiceWorker 404 ->
  fixed by copying it (now 200).
- `HandleStudio is not defined`: the wxWebView login page posts
  `{command:"studio_userlogin"}`/"(studio_useroffline)" to the page and no handler
  is registered in the wasm build. This is the bridge the cloud login UI needs.
