#!/bin/bash
# Verify the three things the user reported: no login entry, blank machine images,
# and third-party content in the UI.
set -u
B=https://127.0.0.1:8098
C=/tmp/v3.txt; rm -f $C

echo "=== 1. a visible sign-in entry ==="
curl -sk -m 20 -c $C -o /dev/null -d "user=admin&pass=test123456" "$B/admin/login"
page=$(curl -sk -m 20 -b $C "$B/")
case "$page" in *b3d-login-bridge*) echo "  bridge injected: yes";; *) echo "  bridge injected: NO";; esac
bridge=$(curl -sk -m 20 -b $C "$B/b3d-login-bridge.js")
case "$bridge" in *b3d-signin*) echo "  sign-in button in the bridge: YES";; *) echo "  sign-in button: MISSING";; esac
case "$bridge" in *"登录拓竹账号"*) echo "  button label present: YES";; *) echo "  button label: MISSING";; esac

echo
echo "=== 2. no third-party helper content in the served bridge ==="
n=$(printf "%s" "$bridge" | grep -ciE "boolean3d|B3DHelper|slicers\." || true)
echo "  third-party references in the bridge: $n (want 0)"

echo
echo "=== 3. the dead image host is remapped ==="
docker exec b3d-adm sh -c "grep oss-cdn /etc/hosts" 2>/dev/null | sed "s/^/  hosts: /" || echo "  no hosts entry"
printf "  oss-cdn now resolves to: "
docker exec b3d-adm sh -c "getent hosts oss-cdn.bambulab.com | awk '{print \$1}'" 2>/dev/null || echo "unresolved"
printf "  can it serve an avatar: "
docker exec b3d-adm sh -c "curl -s -m 12 -o /dev/null -w \"%{http_code}\n\" https://oss-cdn.bambulab.com/default/avatar.png" 2>/dev/null || echo "failed"

echo
echo "=== 4. the app still loads and login endpoint is intact ==="
printf "  /cloud-login/status -> "
curl -sk -m 20 -o /dev/null -w "%{http_code}\n" "$B/cloud-login/status"
printf "  /bambustudio.wasm   -> "
curl -sk -m 90 -o /dev/null -w "%{http_code} %{size_download}B\n" -b $C "$B/bambustudio.wasm"