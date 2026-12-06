#!/bin/bash
# Reclaim disk on 211 without touching anything the running deployment needs.
set -u
echo "=== before ==="
df -h / | tail -1

echo "=== superseded build dirs (keep b3dgoal/src, it is the source of truth) ==="
for d in /opt/relbuild /opt/b3dfix /opt/b3di /opt/b3dj /opt/b3dbuild; do
  [ -d "$d" ] && { sz=$(du -sh "$d" | cut -f1); rm -rf "$d"; echo "  removed $d ($sz)"; }
done

echo "=== dangling images left by the rebuild loop ==="
docker image prune -f 2>&1 | tail -1

echo "=== unused volumes (keeps any attached to a container) ==="
docker volume prune -f 2>&1 | tail -1

echo "=== build cache ==="
docker builder prune -f 2>&1 | tail -1

echo
echo "=== after ==="
df -h / | tail -1
echo
echo "=== deployment still intact ==="
docker ps --filter name=b3d-cloud --format '  {{.Names}} {{.Status}} {{.Image}}'
curl -sk -o /dev/null -w '  healthz=%{http_code}\n' https://127.0.0.1:8140/healthz
curl -sk -o /dev/null -w '  wasm=%{http_code}\n'    https://127.0.0.1:8140/bambustudio.wasm
curl -sk -o /dev/null -w '  login=%{http_code}\n'   https://127.0.0.1:8140/cloud-login/status
echo "  source tree: $(ls /opt/b3dgoal/src 2>/dev/null | tr '\n' ' ')"
