#!/bin/bash
# Route /cloud (websocket) on the b3d vhost to the gateway.
set -eu
CONF=/etc/nginx/sites-available/b3d
if grep -q 'location ^~ /cloud' "$CONF"; then
  echo "already patched"
else
  awk '
    /location \^~ \/bambu-api\// && !done {
      print "    # The browser\047s only door to the cloud plugin."
      print "    location ^~ /cloud {"
      print "        proxy_pass http://127.0.0.1:8200/;"
      print "        proxy_http_version 1.1;"
      print "        proxy_set_header Upgrade $http_upgrade;"
      print "        proxy_set_header Connection \"upgrade\";"
      print "        proxy_set_header Host $host;"
      print "        proxy_read_timeout 3600s;"
      print "        proxy_send_timeout 3600s;"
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
