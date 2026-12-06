#!/bin/bash
# Install and start the two cloud-side units, then wire nginx to the gateway.
set -u
install -m 0644 /opt/b3d-agentd.service  /etc/systemd/system/b3d-agentd.service
install -m 0644 /opt/b3d-gateway.service /etc/systemd/system/b3d-gateway.service
systemctl daemon-reload
pkill -f "agentd /run/b3d" 2>/dev/null
pkill -f "b3d/gateway.mjs" 2>/dev/null
sleep 1
systemctl enable --now b3d-agentd
sleep 2
systemctl enable --now b3d-gateway
sleep 2
echo "agentd:  $(systemctl is-active b3d-agentd)"
echo "gateway: $(systemctl is-active b3d-gateway)"
echo "--- agentd log ---"
journalctl -u b3d-agentd -n 5 --no-pager 2>&1 | tail -5
echo "--- gateway log ---"
journalctl -u b3d-gateway -n 5 --no-pager 2>&1 | tail -5
echo "--- nginx ws route ---"
bash /opt/patch-ws.sh 2>&1 | tail -4
echo "--- ws through nginx ---"
node /opt/b3d/wsclient.mjs wss://127.0.0.1:8100/cloud version 2>&1 | tail -4 || true
node /opt/b3d/wsclient.mjs ws://127.0.0.1:8200/ version 2>&1 | tail -3
