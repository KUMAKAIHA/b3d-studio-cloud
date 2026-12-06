# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 14:45 CST

## MILESTONE 120: a container can start healthy while serving nothing

Checked the entrypoint order for the new bundle and found the sequence is correct:

```
line 18  no payload?
line 22  fetch the bundle
line 23  unpack into /opt/b3d/www
line 58  create bambu/resources alias    (resources now exists)
line 65  fix-site-refs
```

So the alias will be created for the new bundle without help, and the live deployment
confirms both paths serve (`bambu/resources/... 200`, `resources/... 200`).

### The defect that ordering exposed

If the fetch failed, the entrypoint printed a **warning** and carried on:

```
[b3d] WARNING: could not fetch the site bundle
[b3d] starting agentd ... starting nginx
```

nginx then serves an empty directory. `/healthz` answers 200 because it is a static
return. The container reports **healthy** and the app is blank — indistinguishable from
a working deployment until someone opens it in a browser.

Now it exits instead:

```sh
if [ ! -f /opt/b3d/www/bambustudio.wasm ] && [ ! -f /opt/b3d/www/index.html ]; then
    echo "[b3d] FATAL: site directory has no payload; refusing to serve an empty app"
    exit 1
fi
```

Docker then shows the container as restarting, and the deploy pre-flight would catch it
on the spare port — which is the whole point of having put that gate in.

Verified the current production would pass this check (both files present), so the
change cannot strand the running deployment.

## Defect count: 34

Three of them are "reports success while doing nothing": nginx answering 200 for missing
files, callback setters returning 0 without storing, and this. The shape keeps recurring
because a silent no-op is the cheapest thing to write.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable |
| official source transpiled | done |
| official closed plugin (server) | done |
| multi-account isolation | done |
| low memory | 64.4 MiB idle |
| CI -> Docker image | green |
| CI -> wasm bundle | Build ~63 min of ~360 |
| empty-site guard | added; current deployment verified exempt |
| login | flow reaches the printer step |
| **GUI drives the cloud path** | waiting |

## Next Action
Watch the build.

## BLOCKED
Real account sign-in; one human file-pick for slicing.