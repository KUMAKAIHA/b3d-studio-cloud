#!/bin/bash
# End-to-end test of agentd: start the daemon, drive it over the socket, stop it.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
SOCK=/tmp/b3dtest/agentd.sock
CFG=/tmp/b3dtest/agents
SO=${SO:-/opt/b3dgoal/plugin/x/libbambu_networking.so}

rm -rf /tmp/b3dtest; mkdir -p /tmp/b3dtest
gcc -O1 -o "$HERE/agentctl" "$HERE/src/agentctl.c" || exit 9

"$HERE/agentd" "$SOCK" "$SO" "$CFG" > /tmp/b3dtest/daemon.log 2>&1 &
DPID=$!
for i in $(seq 1 50); do [ -S "$SOCK" ] && break; sleep 0.1; done
if [ ! -S "$SOCK" ]; then echo "FAIL: socket never appeared"; cat /tmp/b3dtest/daemon.log; kill $DPID 2>/dev/null; exit 1; fi
echo "socket ready"

run() { printf '%-22s -> ' "$1"; "$HERE/agentctl" "$SOCK" "$1" "${2:-}" 2>&1 | head -3; }

run version
run is_login
run host
run connect_server
sleep 1
run server_connected
run refresh_connection
run install_cert
run start_discovery 1
run multi_machine 1
run quit

echo "--- daemon log ---"
head -20 /tmp/b3dtest/daemon.log
kill $DPID 2>/dev/null
wait $DPID 2>/dev/null
echo "done"
