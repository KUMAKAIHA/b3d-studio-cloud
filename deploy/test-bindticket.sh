#!/bin/bash
# Confirm bind_ticket now resolves: -99 means the symbol lookup failed, anything
# else means the plugin actually ran the call.
set -u
BIN=/opt/b3dj/agentd/agentd
SOCK=/tmp/bt/agentd.sock
CFG=/tmp/bt/agents
SO=/opt/b3d/plugin/libbambu_networking.so

pkill -f "agentd $SOCK" 2>/dev/null
rm -rf /tmp/bt; mkdir -p /tmp/bt/agents
"$BIN" "$SOCK" "$SO" "$CFG" > /tmp/bt/d.log 2>&1 &
P=$!
for i in $(seq 1 80); do [ -S "$SOCK" ] && break; sleep 0.1; done
[ -S "$SOCK" ] || { echo FAIL; exit 1; }

echo "=== bind_ticket (was -99 = symbol not found) ==="
/opt/b3dj/agentd/agentctl "$SOCK" bind_ticket "" 2>/dev/null | tail -1
echo "=== print_info ==="
/opt/b3dj/agentd/agentctl "$SOCK" print_info "" 2>/dev/null | tail -1
echo "=== version ==="
/opt/b3dj/agentd/agentctl "$SOCK" version "" 2>/dev/null | tail -1
kill $P 2>/dev/null
