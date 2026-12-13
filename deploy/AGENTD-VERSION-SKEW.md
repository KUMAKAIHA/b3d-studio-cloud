# Upgrading a host whose agentd is older than its bundle

Deploying the wasm bundle to 211 produced a GUI that painted 37 canvases and then failed every cloud call:

    [17s] PASS canvas count = 37
    [17s] OK   failed requests = 0
    [17s] FAIL http >= 400 = 4
    [18s] FAIL cloud round trip = empty
    [18s] FAIL plugin API reachable (studio_info_url) =

## Two independent artefacts

A deployment replaces `<www>` and restarts the container. That covers the browser side only. The cloud
commands go browser -> nginx /cloud -> gateway.mjs :8200 -> agentd :/run/b3d/agentd.sock -> dlopen'd plugin,
and agentd is a native binary INSIDE the image, untouched by a bundle swap.

Measured difference between the two hosts at the moment of failure:

| | 202 (working) | 211 (failing) |
|---|---|---|
| agentd size | 310336 bytes | 250304 bytes |
| built | Dec 13 | Dec 7 |
| `event_probe` in binary | 1 | **0** |
| `studio_info_url` in binary | 1 | **0** |

The bundle already spoke those commands. agentd did not know them, so it answered nothing and the bridge
resolved `empty`. The 4xx entries were unrelated: four homepage images returning 429 under concurrent load.

## Why the usual gates did not catch it

Everything that passed before the failure was true:

    provenance gate        not compose-managed (correct)
    served path resolved   volume _data, writes provably reach the container
    bundle verification    wasm 64517071, data 387663928, 65 cloud symbols
    health after restart   200

The bundle WAS correct. The container restarted correctly. Only the cloud round trip distinguished
'the page works' from 'the product works', which is exactly why that check exists.

## The fix, and why it is safe here

211's agentd is baked into the image (no bind mount for it), so replacing it means replacing a layer file.
Checked first that this is possible on this host: `/usr/local/bin` is writable, `g++` is present, and the
image still carries the include tree at `/opt/b3d/build/agentd/{src,third_party_root}`.

    docker cp agentd-src.cpp b3d-cloud:/tmp/agentd-src.cpp
    docker exec b3d-cloud sh -c 'g++ -std=c++17 -O2 -Wall -Wextra -Wno-unused-parameter \
        -DB3D_CLIENT_VERSION=\"02.09.02.62\" \
        -I /opt/b3d/build/agentd/src -I /opt/b3d/build/agentd/third_party_root \
        -o /tmp/b3d-agentd.next /tmp/agentd-src.cpp -ldl -lpthread'
    docker exec b3d-cloud sh -c 'cp -a /usr/local/bin/b3d-agentd /usr/local/bin/b3d-agentd.bak-$(date +%s)'
    docker exec b3d-cloud sh -c 'cp /tmp/b3d-agentd.next /usr/local/bin/b3d-agentd.new \
        && chmod 755 /usr/local/bin/b3d-agentd.new \
        && mv -f /usr/local/bin/b3d-agentd.new /usr/local/bin/b3d-agentd'
    docker restart b3d-cloud

`mv` over the path, not `cp` into it: the running process pins the inode and an in-place write returns
ETXTBSY. The rename gives a new inode and the restart execs it.

## Result

    agentd 310336 bytes, `event_probe` present
    acceptance from another host over the real network: ALL PASS
      canvas 37, failed requests 0, http>=400 0, page errors 0,
      cloud round trip = probe-accepted,
      plugin API reachable = https://api.bambulab.cn/v1/iot-service/api/slicer/resource

## Rule for the next host

Before declaring a deploy done, compare the binary, not just the bundle:

    docker exec <c> sh -c 'strings /usr/local/bin/b3d-agentd | grep -c event_probe'

0 means the host's agentd predates the bundle that was just installed, and every cloud call will return
empty no matter how correct the bundle is.