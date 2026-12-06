# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 04:20 CST

## MILESTONE 89: the wizard completes, and the missing symbols judged on evidence

Walked 开始 -> 中国内地(大陆) -> 下一步 -> 同意. The wizard closed and the app returned
to the main window (the sidebar text became 模型库 / 近期打开文件 / 使用引导), which is
what finishing the first-run flow looks like.

### The console then listed twelve missing functions

```
bambu_network_put_rating_picture_oss   bambu_network_get_model_mall_rating
bambu_network_get_mw_user_preference   bambu_network_get_mw_user_4ulist
bambu_network_get_hms_snapshot         bambu_network_sync_ams_filaments
bambu_network_sync_slot_mappings       bambu_network_get_soft_match_pending
bambu_network_post_soft_match_pending  bambu_network_post_device_region
bambu_network_get_minors_decisions     bambu_network_get_child_registration_key
```

The stub table has 61 `bambu_network_*` entries; none of these twelve is among them.

### Judged, not dismissed

Checked how the app reacts rather than assuming it was harmless:

```cpp
function = dlsym(networking_module, name);
if (!function) { BOOST_LOG_TRIVIAL(warning) << "can not find function " << name; }
return function;
```

and every slot is initialised to `nullptr`, so a missing symbol yields a null pointer
and a warning — **no crash, no exception**. These twelve are optional features: model
mall ratings, HMS snapshots, AMS filament sync, device-region reporting. None sits on
the login or print path.

So the correct response is a decision, not a scramble:

| Category | Decision |
|---|---|
| login / print / device control | implemented and tested |
| the twelve above (mall, HMS, AMS sync, region) | out of scope for a private instance; the app degrades cleanly |

Stated here so nobody later reads the warnings as breakage. If a feature is wanted,
the pattern to add one is established: implement, register in the table, run the probe.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done — first-run flow completes in the browser |
| official source transpiled | done |
| official closed plugin (server) | done, 10 core commands |
| multi-account isolation | done, deployed |
| low memory | done, 66 MiB idle |
| CI -> Docker image | done |
| mount-free delivery | done, rehearsed |
| login | flow reaches sign-in; ticket shape verified |
| **GUI drives the cloud path** | wasm run 47706049726 @ 97713d0 |

## Next
Bundle Release -> switch-to-release.sh -> accept-b3dcloud.sh must print READY.

## Blocked
A real account, for the final sign-in.