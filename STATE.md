# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 15:00 CST

## MILESTONE 45: every shipped web page verified reachable

After shipping resources and fixing the fake 200, each page was mapped to its real
entry file and requested through the app's own path prefix:

```
agreement          -> page.html             [200]
device             -> missing_connection.html [200]
device_page        -> index.html            [200]
device_page_html   -> ams_hotend.html       [200]
fila_manager       -> index.html            [200]
filament_create    -> edit_filament.html    [200]
flush              -> NozzleListTable.html  [200]
guide              -> index.html            [200]
helio              -> helio_service_cn.html [200]
homepage3          -> disconnect.html       [200]
login              -> error.html            [200]
model              -> index.html            [200]
model_new          -> black.html            [200]
```

13 of 13 pages serve. `data/`, `image/`, `include/` are asset directories with no
HTML, which is correct.

`device_page` is the one that matters most for the objective: it is the Device tab
UI, and it loads. That is the interface a signed-in user lands on to see printers
and start jobs.

## The alias is now automatic

The app asks for `bambu/resources/<page>`; the bundle ships `resources/<page>`. The
entrypoint now creates the symlink at boot and logs the page count:

```sh
if [ -d /opt/b3d/www/resources ] && [ ! -e /opt/b3d/www/bambu/resources ]; then
  mkdir -p /opt/b3d/www/bambu
  ln -sfn ../resources /opt/b3d/www/bambu/resources
fi
echo "[b3d] resources: $(ls /opt/b3d/www/resources/web | wc -l) web pages"
```

Without it every fresh container 404s the app's own pages until someone remembers.

## What was actually broken, in order

| # | Defect | Symptom |
|---|---|---|
| 13 | resources never bundled (274 MB) | every wxWebView page 404 |
| 14 | nginx answered 200 for missing files | 404s disguised as the app shell |
| 14b | `try_files ... /index.html =404` is invalid | the fix appeared to work but did not |

14b is the one worth remembering: `=404` must stand alone as a fallback. Trailing
after a URI it is discarded, so `index.html` kept winning and the fake 200 survived
an entire rebuild. Only re-running the same probe exposed it.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done; 13/13 pages serve |
| official source transpiled | done |
| official closed plugin (server) | done, 10 commands |
| multi-account isolation | done |
| low memory | done |
| CI -> Docker image | done; resources now bundled |
| mount-free delivery | done |
| login transport + state | done |
| GUI drives the cloud path | waiting on the wasm bundle |

## Build

```
47699226827 @ 14fc2a0   Build running (~17 min in)
```

Note: that run predates the resources fix (750df57), so its bundle will still lack
`resources/`. Production has them via the manual transfer; the next run will carry
them natively.

## Next
Re-run `wasm.yml` once this one finishes (or cancel it) so the Release includes
`resources/`, then `switch-to-release.sh`.

## Blocked
Human sign-in; sign-in page behind Cloudflare.
