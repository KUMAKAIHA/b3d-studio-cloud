# Where tests run

**211 is the deployment target. It is not a test machine.**

A rule from the user, 2026-12-09. Written down because I broke it: while chasing why the
bundle came up blank I started a comparison container on 211, ran repeated `docker exec`
probes inside the production container, and briefly copied the previous `.wasm` over the
live site to isolate the crash. The experiment was the right one and it found the root cause
in a single step - it just belonged on 202.

## The split

| Where | What |
|---|---|
| GitHub Actions | anything a workflow can assert: bundle contents, exports, worker pair, gzip, image identity, the config-hash check |
| 202 | rendering, canvas counts, slicing, and container A/B - it already builds the wasm |
| 211 | the final `docker run` of an accepted image, plus read-only health checks |

## Running a bundle check on 202

```bash
# from the workstation
scp -i ./.secrets/forxshell -P 22022 \
    b3dcloud/deploy/validate-bundle-on-202.sh \
    b3dcloud/deploy/accept-release.sh \
    root@192.168.100.202:/opt/

ssh -i ./.secrets/forxshell -p 22022 root@192.168.100.202 \
    "bash /opt/validate-bundle-on-202.sh /tmp/site.tar.gz 8090"
```

It checks acceptance, starts the container on a spare port, fetches every file the runtime
asks for, and - the part that matters - refuses a bundle that exports
`bambu_network_get_user_nickname`. That export is what produced
`RuntimeError: function signature mismatch` and a nearly blank GUI on 2026-12-09: 2 canvases
instead of 36, no wizard, every `wx.postMessage` dropped. The name does not exist anywhere in
the BambuStudio source tree, so nothing calls it - a symbol with no caller is not worth a
broken app.

## What 202 cannot check yet

It has no headless browser, so the container-level script stops at HTTP and symbol checks and
says so in its own output ("GUI rendering itself NOT verified here"). For rendering, drive a
local Chrome against 202:

```bash
B3D_URL=https://192.168.100.202:8090/ node b3dcloud/deploy/e2e-ui.mjs
```

`e2e-ui.mjs` already reads `B3D_URL`, so the target is a parameter, not an edit.

## The lesson that is not about machines

For the whole life of the bundle path, acceptance passed, eight paths returned 200, and the
wasm carried 130 stub symbols. None of those look at whether the app **starts**. The first
number that could tell the difference was the canvas count - and it only became visible after
the switch was already serving the broken bundle. A smoke test that never renders cannot
catch a bundle that does not render.