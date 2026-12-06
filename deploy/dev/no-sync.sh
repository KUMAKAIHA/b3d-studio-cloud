#!/bin/bash
# The app tries to sync system presets from Bambu's server on every start
# (GUI_App.cpp:1548, gated by the official app_config key "sync_system_preset").
# Behind an isolated host that sync never completes and the status panel sits on
# "Downloading...". Turning the official switch off is a supported setting, not
# a source patch.
set -eu
echo "=== is the key present anywhere we can set before boot? ==="
grep -ao 'sync_system_preset' /opt/b3d/www/bambustudio.js | head -1
echo
echo "=== how does the web build persist app_config? ==="
strings -n 8 /opt/b3d/www/bambustudio.data 2>/dev/null | grep -m5 -i 'BambuStudio.conf\|app_config' || echo "(not in data image)"
echo
echo "NOTE: in the wasm build app_config lives in MEMFS/IDBFS created at runtime,"
echo "so the switch has to be set by the page before start() - see NOTES below."
