#!/bin/bash
# Run at container boot and after unpacking a bundle.
#
# Upstream references ../homepage/js/{jquery,json2,globalapi,home}.js from the device
# page, but ships only homepage3/ and only home.js in it. The Device tab setup page
# therefore loads without its libraries. The files exist elsewhere in resources/, so
# satisfy the path the html asks for rather than editing the html.
set -u
W=/opt/b3d/www/resources/web
[ -d "$W" ] || exit 0

DST="$W/homepage/js"
mkdir -p "$DST" 2>/dev/null || exit 0

copied=0
for f in jquery-3.6.0.min.js json2.js globalapi.js; do
  if [ ! -f "$DST/$f" ] && [ -f "$W/login/js/$f" ]; then
    cp -f "$W/login/js/$f" "$DST/$f" 2>/dev/null && copied=$((copied+1))
  fi
done
if [ ! -f "$DST/home.js" ] && [ -f "$W/homepage3/js/home.js" ]; then
  cp -f "$W/homepage3/js/home.js" "$DST/home.js" 2>/dev/null && copied=$((copied+1))
fi
[ "$copied" -gt 0 ] && echo "[b3d] page refs: filled $copied file(s) into homepage/js"
exit 0
