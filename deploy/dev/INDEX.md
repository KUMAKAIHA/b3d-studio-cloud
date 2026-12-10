# deploy/dev index

184 scripts accumulated here while this project was being figured out. Most are
one-shot probes that answered a question once. Only a few are paths anyone should run
today; the rest are kept because each encodes a measurement that cost hours, and
deleting them would throw away the reasoning along with the script.

**If you are deploying, use `release-to-202.sh <tag>` and nothing else.** It is the
one path from a published release to a verified deployment, and it rolls back on
failure.

## Entry points

- `accept-delivery.sh`
- `accept-new.sh`
- `deploy-202.sh`
- `drill-full-restart.sh`
- `drill-restart.sh`
- `install-211.sh`
- `release-to-202.sh`
- `run-container-211.sh`

## Referenced by other scripts or docs

- `inject-hfs.sh` <- STATE.md, .github/workflows/wasm.yml
- `patch-login-nginx.sh` <- start-login.sh
- `patch-ws.sh` <- install-services.sh

## Historical probes (run by hand, kept as measurements)

Grouped by what they were investigating. The grouping comes from filename prefixes, so two
per category were spot-checked against each script's own header comment - all five matched:

    link experiments   final-link.sh       "Build the atomics libpng and relink bambustudio.html"
    deploy/rollback    confirm-good.sh     "Confirm the running container is actually healthy..."
    verify/probes      catch-console.sh    "The page stays on Downloading data... with 0 canvases"
    assets/png         build-png-mt.sh     "Build libpng WITH pthreads/atomics, then relink"
    acceptance         concurrent-load.sh  "Eight simultaneous sessions..."

Filename-derived, verified against intent. If you add a script here, give it a header comment
that says what question it answered - that comment is the only real documentation these have.

### contract / link experiments (21)

- `final-link.sh`
- `link-all.sh`
- `link-clean.sh`
- `link-complete.sh`
- `link-full.sh`
- `link-lj.sh`
- `link-nodup.sh`
- `link-nosetjmp.sh`
- `link-v2.sh`
- `link-v3.sh`
- `link-v4.sh`
- `link-variant.sh`
- `relink-err.sh`
- `relink-final.sh`
- `relink-final2.sh`
- `relink-locked.sh`
- `relink-noport.sh`
- `relink.sh`
- `relink2.sh`
- `relink3.sh`
- `t-iso.sh`

### deploy and rollback rehearsals (15)

- `confirm-good.sh`
- `deploy-and-confirm.sh`
- `deploy-and-measure.sh`
- `deploy-and-verify.sh`
- `deploy-chan-fix.sh`
- `deploy-final.sh`
- `deploy-notices.sh`
- `deploy-revert-verify.sh`
- `deploy-wait-fix.sh`
- `emergency-restore.sh`
- `recreate2-202.sh`
- `rehearse-fetch.sh`
- `rehearse-switch.sh`
- `resume-202.sh`
- `switch-ghcr.sh`

### verification and probes (59)

- `catch-console.sh`
- `check-211.sh`
- `check-agentd-build.sh`
- `check-bambu-thumbs.sh`
- `check-disk-trend.sh`
- `check-fallback.sh`
- `check-fetch-res.sh`
- `check-pages-integrity.sh`
- `check-persistence.sh`
- `check-session-leak.sh`
- `check-slicer-ready.sh`
- `check-which-image-is-good.sh`
- `check-ws-endpoint.sh`
- `diag-page.sh`
- `hash-check.sh`
- `image-validity.sh`
- `measure-fork-per-page.sh`
- `measure-memory.sh`
- `probe-obj.sh`
- `probe-page.sh`
- `probe-png.sh`
- `probe-public-callback.sh`
- `probe-redirect.sh`
- `probe-seed-cond.sh`
- `test-bindticket.sh`
- `test-boot-fix.sh`
- `test-idle.sh`
- `test-image.sh`
- `test-login-socket.sh`
- `test-preflight.sh`
- `test-pruner.sh`
- `test-reaper.sh`
- `test-rel2.sh`
- `test-rel3.sh`
- `test-seed-final.sh`
- `test-seed.sh`
- `test-seed2.sh`
- `test-seed3.sh`
- `test-site-url.sh`
- `verify-admin.sh`
- `verify-browser.sh`
- `verify-browser2.sh`
- `verify-coldstart.sh`
- `verify-escaping.sh`
- `verify-fixes.sh`
- `verify-gui.sh`
- `verify-healthz.sh`
- `verify-imgrewrite.sh`
- `verify-isolation-fix.sh`
- `verify-isolation.sh`
- `verify-lazy.sh`
- `verify-login-fix.sh`
- `verify-multi-session.sh`
- `verify-on-host.sh`
- `verify-prod-isolation.sh`
- `verify-reaper.sh`
- `verify-reset.sh`
- `verify-roles.sh`
- `who-is-using.sh`

### asset / png / resources (15)

- `build-png-mt.sh`
- `build-png-src.sh`
- `build-png-zlib.sh`
- `force-png-mt.sh`
- `make-png-final.sh`
- `port-png.sh`
- `probe-png.sh`
- `prune-211.sh`
- `prune-images.sh`
- `prune-stale.sh`
- `rebuild-png.sh`
- `ship-res-direct.sh`
- `ship-res-http.sh`
- `ship-resources.sh`
- `total-payload.sh`

### acceptance variants (17)

- `acc-run.sh`
- `concurrent-load.sh`
- `load-run.sh`
- `prove-accept.sh`
- `prove-gzip.sh`
- `prove-nomount.sh`
- `repro-bs.sh`
- `repro-bs2.sh`
- `repro-bs3.sh`
- `repro-bs4.sh`
- `repro-smoke.sh`
- `reproduce-smoke.sh`
- `run-acc.sh`
- `run2.sh`
- `run3.sh`
- `run4.sh`
- `soak-test.sh`

### misc one-offs (173)

- `acc-run.sh`
- `add-favicon.sh`
- `bitcode-check.sh`
- `build-png-mt.sh`
- `build-png-src.sh`
- `build-png-zlib.sh`
- `catch-console.sh`
- `cc-debug.sh`
- `check-211.sh`
- `check-agentd-build.sh`
- `check-bambu-thumbs.sh`
- `check-disk-trend.sh`
- `check-fallback.sh`
- `check-fetch-res.sh`
- `check-pages-integrity.sh`
- `check-persistence.sh`
- `check-session-leak.sh`
- `check-slicer-ready.sh`
- `check-which-image-is-good.sh`
- `check-ws-endpoint.sh`
- `cleanup-211.sh`
- `concurrent-load.sh`
- `confirm-good.sh`
- `d2.sh`
- `debug-seed.sh`
- `deploy-and-confirm.sh`
- `deploy-and-measure.sh`
- `deploy-and-verify.sh`
- `deploy-chan-fix.sh`
- `deploy-final.sh`
- `deploy-notices.sh`
- `deploy-revert-verify.sh`
- `deploy-wait-fix.sh`
- `diag-page.sh`
- `dl6.sh`
- `docker-fail.sh`
- `embuilder-full.sh`
- `emergency-restore.sh`
- `err-only.sh`
- `err-persist.sh`
- `final-check.sh`
- `final-link.sh`
- `find-link.sh`
- `find-missing-js.sh`
- `find-thumb-404.sh`
- `fix-login-route.sh`
- `fix-longjmp.sh`
- `fix-page-refs.sh`
- `force-png-mt.sh`
- `get-fail-log.sh`
- `hash-check.sh`
- `image-validity.sh`
- `inject-bridge.sh`
- `install-services.sh`
- `link-all.sh`
- `link-clean.sh`
- `link-complete.sh`
- `link-full.sh`
- `link-lj.sh`
- `link-nodup.sh`
- `link-nosetjmp.sh`
- `link-v2.sh`
- `link-v3.sh`
- `link-v4.sh`
- `link-variant.sh`
- `list-web-pages.sh`
- `load-run.sh`
- `make-png-final.sh`
- `make-test-stl.sh`
- `measure-fork-per-page.sh`
- `measure-memory.sh`
- `no-sync.sh`
- `patch-nginx.sh`
- `port-png.sh`
- `probe-obj.sh`
- `probe-page.sh`
- `probe-png.sh`
- `probe-public-callback.sh`
- `probe-redirect.sh`
- `probe-seed-cond.sh`
- `prove-accept.sh`
- `prove-gzip.sh`
- `prove-nomount.sh`
- `prune-211.sh`
- `prune-images.sh`
- `prune-stale.sh`
- `pull-build.sh`
- `pull-ghcr.sh`
- `pull-resources.sh`
- `rebuild-direct.sh`
- `rebuild-png.sh`
- `rebuild-stub.sh`
- `recheck-cloud.sh`
- `recompile-check.sh`
- `recreate2-202.sh`
- `regen-cert.sh`
- `rehearse-fetch.sh`
- `rehearse-switch.sh`
- `relink-err.sh`
- `relink-final.sh`
- `relink-final2.sh`
- `relink-locked.sh`
- `relink-noport.sh`
- `relink.sh`
- `relink2.sh`
- `relink3.sh`
- `repro-bs.sh`
- `repro-bs2.sh`
- `repro-bs3.sh`
- `repro-bs4.sh`
- `repro-smoke.sh`
- `reproduce-smoke.sh`
- `resume-202.sh`
- `run-acc.sh`
- `run-agentd.sh`
- `run2.sh`
- `run3.sh`
- `run4.sh`
- `seed-profiles.sh`
- `serve-and-pull.sh`
- `serve-build.sh`
- `serve-persistent.sh`
- `ship-res-direct.sh`
- `ship-res-http.sh`
- `ship-resources.sh`
- `shots-admin.sh`
- `soak-test.sh`
- `start-login.sh`
- `stress-gateway.sh`
- `switch-ghcr.sh`
- `sync-build.sh`
- `sync-check.sh`
- `t-iso.sh`
- `test-bindticket.sh`
- `test-boot-fix.sh`
- `test-idle.sh`
- `test-image.sh`
- `test-login-socket.sh`
- `test-preflight.sh`
- `test-pruner.sh`
- `test-reaper.sh`
- `test-rel2.sh`
- `test-rel3.sh`
- `test-seed-final.sh`
- `test-seed.sh`
- `test-seed2.sh`
- `test-seed3.sh`
- `test-site-url.sh`
- `tls-setup.sh`
- `total-payload.sh`
- `verify-admin.sh`
- `verify-browser.sh`
- `verify-browser2.sh`
- `verify-coldstart.sh`
- `verify-escaping.sh`
- `verify-fixes.sh`
- `verify-gui.sh`
- `verify-healthz.sh`
- `verify-imgrewrite.sh`
- `verify-isolation-fix.sh`
- `verify-isolation.sh`
- `verify-lazy.sh`
- `verify-login-fix.sh`
- `verify-multi-session.sh`
- `verify-on-host.sh`
- `verify-prod-isolation.sh`
- `verify-reaper.sh`
- `verify-reset.sh`
- `verify-roles.sh`
- `w.sh`
- `wait-reap.sh`
- `watch-reap.sh`
- `who-is-using.sh`

