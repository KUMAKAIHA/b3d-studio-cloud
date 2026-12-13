# Upgrading the production host (211) - the procedure, with the traps that cost cycles to find

Everything below was exercised on the test host (202). Each step exists because something failed without it.

## Where to run this from

From the workstation that has the repository checkout - the deploy scripts live in `deploy/` of the repo,
not on the hosts. Verified on 202: `/opt/b3d` holds only `adm`, `agsrc`, `pw`, `shots`, `verify`, so
`bash deploy/deploy-bundle.sh` there fails with 'no such file'. The scripts reach the hosts over ssh and do
their work remotely, which is why they work from anywhere with the key and the checkout.

Only `deploy/pw/accept-web.mjs` has to exist ON the host (it is uploaded to /opt/b3d/pw before use).
## Preconditions, in order

    # 1. is this container compose-managed? (exit 1 = it is not, which is expected here)
    bash deploy/check-target-provenance.sh 192.168.100.211

    # 2. what path does the container ACTUALLY read?
    served=$(bash deploy/find-served-path.sh 192.168.100.211 | sed -n 's/^  SERVED_PATH=//p')
    echo "$served"

Step 2 is not optional. 211's container mounts a docker VOLUME at /opt/b3d/www, and the host directory of
that name is a stale copy made once at container creation. Deploying to the directory name silently
changes nothing the container serves, while every check in the deploy script passes.

On 211 the answer is:

    type    volume
    source  /var/lib/docker/volumes/56193858caba005f30b105ac6127baf1e280e1b54bde35250b06d4129f717caa/_data

## The upgrade

    export B3D_CONTAINER=b3d-cloud
    export B3D_WWW=$served
    export B3D_PORT=8140                    # 211 publishes 8140:8100, NOT 202's 8098
    export B3D_SSH_KEY=<path to key>

    bash deploy/deploy-bundle.sh <release-tag> 192.168.100.211

The script now refuses to run when writes to B3D_WWW do not reach the container (step 0, exit 3), so a
wrong path fails loudly instead of producing a false success.

## Verification - must be a real browser, not a code read

    cd /opt/b3d/pw && B3D_TARGET=https://127.0.0.1:8140/ node accept-web.mjs

Expected: 37 canvases, 0 failed requests (ERR_ABORTED excluded), 0 http>=400, 0 page errors, cloud round
trip accepted, plugin API reachable.

## Rolling back

    bash deploy/rollback-bundle.sh 192.168.100.211      # uses the same B3D_WWW

The newer bundle is kept at <www>.rejected-<timestamp>, so a rollback performed in error can be undone.

## Traps that cost a cycle each

### 1. The directory name is not the served path

Writing to /opt/b3d/www on 211 does nothing. Proven by writing a marker and asking the container to read
it: host dir NO, volume _data YES. Comparing file content does not reveal this, because both copies hold
the same old bundle - only a write distinguishes them.

### 2. Static assets need a session

Every URL under the site returns 302 until a session cookie exists - including .wasm, .data and .js. A
probe that skips login reports 'all 302' and looks like a broken bundle. Log in via POST /admin/login
(user/pass form, 302 to /admin) and keep the cookie.

With a session, every asset returns 200:

    index.html            2803      bambustudio.js      1190781
    bambustudio.wasm      64517071  bambustudio.data    387663928
    b3d-login-bridge.js   18654     home-folder-sync.js 70112
    wxwebview-sw.js       23221     favicon.ico         98006

### 3. The entry point is index.html, not bambustudio.html

There is no bambustudio.html in the bundle. The page is index.html (2803 bytes), which loads
bambustudio.js. A completeness check looking for bambustudio.html reports a false failure.

### 4. The binary behind a single-file bind mount cannot be replaced in place

agentd lives at /usr/local/bin/b3d-agentd, bind-mounted read-only from /opt/b3d/adm/b3d-agentd-new.
Writing in place gives ETXTBSY even with the container stopped. The working sequence:

    cp new /opt/b3d/adm/b3d-agentd-new.tmp      # a NEW file, same directory
    mv -f /opt/b3d/adm/b3d-agentd-new.tmp /opt/b3d/adm/b3d-agentd-new   # swap the inode
    docker restart b3d-adm                       # the mount follows the path

Killing only the agentd process is not enough: the supervisor restarts the old binary because the
running process still holds the old inode.

### 5. Headless Chromium needs the JSPI flags

The wx/emscripten GUI runs its synchronous event loop through WebAssembly JSPI, which Playwright's
headless shell does not enable by default. Without these flags the app dies at start-up with
'WebAssembly.Suspending is not a constructor' and renders 0 canvases:

    --use-gl=swiftshader --enable-unsafe-swiftshader
    --enable-features=WebAssemblyJSPI --js-flags=--experimental-wasm-jspi

Copy them from deploy/pw/accept-web.mjs rather than writing a browser script from scratch - omitting them
cost a full measurement cycle on this project.

### 6. A disk-full pull loops instead of failing

When / had 3.4 GB free, a 1.23 GB image pull sat at 'Download complete' and retried the same layer 15
times with no error. Clearing space to 7.8 GB let the layers progress. Note the two causes have the same
symptom: after clearing the disk the pull still retried, and that second cause was the network to
ghcr.io rather than space.

## Current state

    202    healthz 200, 65 cloud symbols, 7.8 GB free, agentd rolled back to the 310336-byte binary
    211    running, untouched, awaiting approval
    main   dc0a669 (ping_bind deadline reverted after measurement)