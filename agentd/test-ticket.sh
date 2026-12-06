#!/bin/bash
# Exercise the official ticket-login path with deliberately bad tickets.
# We are proving the plumbing (symbols bound, HTTP reached, errors surfaced),
# not logging in — that needs a real ticket from the browser.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
SO=/opt/b3dgoal/plugin/x/libbambu_networking.so
SOCK=/tmp/b3dtk/agentd.sock
CFG=/tmp/b3dtk/agents

pkill -f "agentd $SOCK" 2>/dev/null
rm -rf /tmp/b3dtk; mkdir -p /tmp/b3dtk
"$HERE/agentd" "$SOCK" "$SO" "$CFG" > /tmp/b3dtk/daemon.log 2>&1 &
DPID=$!
for i in $(seq 1 60); do [ -S "$SOCK" ] && break; sleep 0.1; done
[ -S "$SOCK" ] || { echo "FAIL: no socket"; cat /tmp/b3dtk/daemon.log; exit 1; }
echo "socket ready"

q() { printf '%-16s -> ' "$1"; timeout 40 "$HERE/agentctl" "$SOCK" "$1" "${2:-}" 2>&1 | grep -v '^-' | tail -1; }

q is_login
q ticket_login ""
q ticket_login "obviously-not-a-real-ticket-000"
q is_login
q host

echo "--- daemon alive ---"
kill -0 $DPID 2>/dev/null && echo YES || echo NO
kill $DPID 2>/dev/null; wait $DPID 2>/dev/null
echo "--- log ---"; head -8 /tmp/b3dtk/daemon.log
