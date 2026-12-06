#!/bin/bash
# Confirm the deployed image really carries the unix-socket login path and that
# a real callback now reaches the plugin instead of failing in the transport.
set -u
echo "=== image carries the fix? ==="
docker exec b3d-cloud grep -c 'AGENTD_SOCK' /opt/b3d/login.mjs 2>/dev/null
echo -n "  new WebSocket occurrences (must be 0 in code): "
docker exec b3d-cloud grep -c 'new WebSocket' /opt/b3d/login.mjs 2>/dev/null || echo 0

echo
echo "=== login server alive ==="
curl -sk -o /dev/null -w '  status=%{http_code}\n' https://127.0.0.1:8140/cloud-login/status
curl -sk 'https://127.0.0.1:8140/cloud-login/status'; echo

echo
echo "=== the handshake the login page performs ==="
curl -sk 'https://127.0.0.1:8140/cloud-login/get_localhost_url'; echo

echo
echo "=== a bad ticket must reach the PLUGIN, not die in transport ==="
echo "  before the fix this returned 'ticket rejected' because sending threw;"
echo "  now it should also say rejected, but for the plugin's reason."
curl -sk -o /dev/null -w '  callback=%{http_code}\n' \
  'https://127.0.0.1:8140/cloud-login/callback?ticket=definitely-not-valid'
sleep 1
curl -sk 'https://127.0.0.1:8140/cloud-login/status'; echo

echo
echo "=== distinguish transport failure from plugin rejection ==="
docker exec b3d-cloud sh -c 'ls -la /opt/b3d/log/ 2>/dev/null | head -3'
