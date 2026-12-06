#!/bin/bash
# Expose /cloud-login/* -> login.mjs:13618.
#
# Careful: "`location ^~ /cloud`" also matches "/cloud-login/..." because ^~
# is a prefix test, and the FIRST matching prefix wins by length — but only if
# both are prefixes. "/cloud-login" is longer so it wins when present; the
# earlier failure was that the block had not been inserted before the regex
# locations took over. Insert it above /cloud and verify.
set -eu
CONF=/etc/nginx/sites-available/b3d
if grep -q 'location \^~ /cloud-login' "$CONF"; then
  echo "already patched"
else
  awk '
    /location \^~ \/cloud \{/ && !done {
      print "    # Login callback. Must come BEFORE /cloud: ^~ compares prefix"
      print "    # length, and nginx keeps the longest matching prefix."
      print "    location ^~ /cloud-login/ {"
      print "        proxy_pass http://127.0.0.1:13618/;"
      print "        proxy_http_version 1.1;"
      print "        proxy_set_header Host $host;"
      print "        proxy_buffering off;"
      print "        add_header Cross-Origin-Opener-Policy   \"same-origin\"  always;"
      print "        add_header Cross-Origin-Embedder-Policy \"require-corp\" always;"
      print "        add_header Cross-Origin-Resource-Policy \"cross-origin\" always;"
      print "    }"
      print ""
      done=1
    }
    { print }
  ' "$CONF" > /tmp/b3d.n && mv /tmp/b3d.n "$CONF"
  echo patched
fi
nginx -t && systemctl reload nginx && echo RELOADED
