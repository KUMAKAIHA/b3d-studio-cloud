#!/bin/bash
# The first-run wizard says "Downloading..." because it has no vendor profiles.
# The build already bundled 2896 profile files; make sure they are what the page
# reads, so the wizard has nothing to fetch.
set -u
SRC="${SRC:-http://192.168.100.202:8901}"
DST=/opt/b3d/www
echo "=== what does the page ask for at startup? ==="
ls -la "$DST" | head -10
echo
echo "=== does the bundle carry profiles inside bambustudio.data? ==="
# The .data file is the emscripten FS image; check for the profile paths.
strings -n 20 "$DST/bambustudio.data" 2>/dev/null | grep -m5 'resources/profiles' || echo "(no plain profile paths)"
echo
echo "=== wizard network target ==="
grep -ao 'api\.bambulab\.com[^"'"'"']*' "$DST/bambustudio.js" 2>/dev/null | sort -u | head -5
grep -ao 'https://[a-z.]*bambulab[a-z.]*' "$DST/bambustudio.js" 2>/dev/null | sort -u | head -8
