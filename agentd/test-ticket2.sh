#!/bin/bash
# Discriminating experiment for get_my_token rc=-1 http=0.
#
# If http stays 0 for a well-formed-looking ticket too, the plugin never emitted
# an HTTP request (stack not up). If http becomes 4xx, the stack works and the
# ticket was simply rejected — meaning the plumbing is fine and we only need a
# real ticket.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
SO=/opt/b3dgoal/plugin/x/libbambu_networking.so
SOCK=/tmp/b3dt2/agentd.sock
CFG=/tmp/b3dt2/agents

pkill -f "agentd $SOCK" 2>/dev/null
rm -rf /tmp/b3dt2; mkdir -p /tmp/b3dt2
"$HERE/agentd" "$SOCK" "$SO" "$CFG" > /tmp/b3dt2/daemon.log 2>&1 &
DPID=$!
for i in $(seq 1 60); do [ -S "$SOCK" ] && break; sleep 0.1; done
[ -S "$SOCK" ] || { echo "FAIL: no socket"; cat /tmp/b3dt2/daemon.log; exit 1; }

# Give start() time to spin up the plugin's threads before the first cloud call.
sleep 3

q() { printf '%-40s -> ' "$1"; timeout 40 "$HERE/agentctl" "$SOCK" "$2" "${3:-}" 2>&1 | grep -v '^-' | tail -1; }

echo "=== baseline ==="
q "version"            version
q "server_connected"   server_connected
q "connect_server"     connect_server
sleep 3
q "server_connected(2)" server_connected

echo "=== ticket shapes ==="
q "empty"                    ticket_login ""
q "jwt-shaped"               ticket_login "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJ4In0.abc"
q "base64-blob-64B"          ticket_login "$(head -c 64 /dev/urandom | base64 | tr -d '\n')"
q "uuid-shaped"              ticket_login "12345678-1234-4123-8123-123456789abc"

kill $DPID 2>/dev/null; wait $DPID 2>/dev/null
echo "--- log ---"; grep -v 'set_cert_file\|set_extra_http' /tmp/b3dt2/daemon.log | head -10
