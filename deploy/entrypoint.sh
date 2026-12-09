#!/bin/bash
# Bring up the four daemons. The GUI bundle is either mounted at /opt/b3d/www or
# fetched from a Release at first start, so the image alone is deployable.
set -u

: "${B3D_COUNTRY:=CN}"
export B3D_COUNTRY

# ── TLS trust for the closed-source plugin ──────────────────────────────────
# libbambu_networking.so carries its own statically linked curl/OpenSSL and does
# NOT use the system store, so every HTTPS call failed with
#   "SSL peer certificate or SSH remote key was not OK"   (rc=-1, http=0)
# even though curl in the same container reached bambulab.cn fine. Pointing the
# plugin's curl at the image's CA bundle is what makes the REST path work:
# before, user_tasks returned `-1`; after, it returns the account's real task
# list, and get_user_print_info returns HTTP 200 with the bound printers.
# (MQTT was never affected - server_connected=1 either way - which is why the
# breakage looked like "the token is rejected" instead of "TLS is unconfigured".)
if [ -f /etc/ssl/certs/ca-certificates.crt ]; then
  : "${SSL_CERT_FILE:=/etc/ssl/certs/ca-certificates.crt}"
  : "${CURL_CA_BUNDLE:=/etc/ssl/certs/ca-certificates.crt}"
  export SSL_CERT_FILE CURL_CA_BUNDLE
  echo "[b3d] plugin CA bundle: $SSL_CERT_FILE"
fi

# ── Optional sign-in seed ───────────────────────────────────────────────────
# A config directory produced by a signed-in desktop BambuStudio (the 768-byte
# BambuNetworkEngine.conf next to it is the encrypted session). Dropping one in
# ./agents/preseed starts every new session already signed in, with no browser
# round-trip: measured, is_login=1 and get_user_id returns the real account.
if [ -z "${B3D_AGENT_SEED:-}" ] && [ -d /var/lib/b3d/preseed ]; then
  B3D_AGENT_SEED=/var/lib/b3d/preseed
fi
export B3D_AGENT_SEED="${B3D_AGENT_SEED:-}"
[ -n "$B3D_AGENT_SEED" ] && echo "[b3d] sign-in seed: $B3D_AGENT_SEED"

echo "[b3d] plugin: $(ls /opt/b3d/plugin/*.so 2>/dev/null | wc -l) shared objects"
if [ ! -f /opt/b3d/plugin/libbambu_networking.so ]; then
  echo "[b3d] WARNING: no network plugin; the GUI will run LAN-only"
fi

# ── GUI bundle ──────────────────────────────────────────────────────────────
# NOTE: the Dockerfile declares VOLUME /opt/b3d/www, so the directory always
# exists (as an anonymous volume) even with no mount. Test for the payload file,
# never for the directory, or a fresh container silently serves nothing.
if [ ! -f /opt/b3d/www/bambustudio.wasm ] && [ ! -f /opt/b3d/www/index.html ]; then
  if [ -n "${B3D_SITE_URL:-}" ]; then
    echo "[b3d] fetching site bundle from B3D_SITE_URL"
    mkdir -p /opt/b3d/www
    if curl -fsSL "$B3D_SITE_URL" -o /tmp/site.tar.gz; then
      tar -xzf /tmp/site.tar.gz -C /opt/b3d/www && rm -f /tmp/site.tar.gz
      [ -f /opt/b3d/www/bambustudio.html ] && mv -f /opt/b3d/www/bambustudio.html /opt/b3d/www/index.html
      echo "[b3d] site bundle unpacked: $(ls /opt/b3d/www | tr '\n' ' ')"
    else
      echo "[b3d] ERROR: could not fetch the site bundle from $B3D_SITE_URL"
    fi
  else
    echo "[b3d] ERROR: no GUI bundle and no B3D_SITE_URL"
  fi
  # Fail loudly if the payload still is not there. A container that starts with an
  # empty site directory answers 200 on /healthz and serves nothing, which looks like
  # a healthy deployment until a user opens it. Refusing to start is the honest
  # outcome: docker will report the container as restarting/failed instead.
  if [ ! -f /opt/b3d/www/bambustudio.wasm ] && [ ! -f /opt/b3d/www/index.html ]; then
    echo "[b3d] FATAL: site directory has no payload; refusing to serve an empty app"
    ls -la /opt/b3d/www 2>/dev/null | head -5
    exit 1
  fi
fi

# ── test model ──────────────────────────────────────────────────────────────
# The GUI cannot load a model without a click, so the end-to-end test fetches one
# over HTTP. That file lived only in a host mount, and the test started 404ing as
# soon as the site came from a bundle. Copy it in from the image on every start,
# so it is present in either delivery mode and cannot drift.
mkdir -p /opt/b3d/www/testmodel
if [ -f /usr/local/share/b3d-testmodel/cube20.stl ]; then
  cp -f /usr/local/share/b3d-testmodel/cube20.stl /opt/b3d/www/testmodel/cube20.stl
  echo "[b3d] test model present: $(stat -c%s /opt/b3d/www/testmodel/cube20.stl) bytes"
else
  echo "[b3d] no test model in the image"
fi

# ── TLS ─────────────────────────────────────────────────────────────────────
if [ ! -f /etc/nginx/b3d-tls/server.crt ]; then
  echo "[b3d] generating self-signed certificate"
  mkdir -p /etc/nginx/b3d-tls
  openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
    -keyout /etc/nginx/b3d-tls/server.key \
    -out    /etc/nginx/b3d-tls/server.crt \
    -subj   "/CN=${B3D_HOST:-b3d}" \
    -addext "subjectAltName=DNS:localhost,IP:127.0.0.1${B3D_HOST:+,IP:$B3D_HOST}" 2>/dev/null
  chmod 600 /etc/nginx/b3d-tls/server.key
fi

# ── login bridge ────────────────────────────────────────────────────────────
# Always refresh the bridge from the image copy. A mounted site directory can
# carry an older one, and a stale bridge is invisible until a login attempt
# fails (observed: b3dLogin undefined while get_localhost_url still worked).
if [ -f /usr/local/share/b3d-login-bridge.js ]; then
  cp -f /usr/local/share/b3d-login-bridge.js /opt/b3d/www/b3d-login-bridge.js
  echo "[b3d] login bridge refreshed from image"
fi

# The app asks for bambu/resources/<page>; the bundle ships resources/<page>.
# Create the alias at boot so a fresh container (or a re-mounted site dir) works
# without a manual step. Missing resources mean every wxWebView frame 404s.
if [ -d /opt/b3d/www/resources ] && [ ! -e /opt/b3d/www/bambu/resources ]; then
  mkdir -p /opt/b3d/www/bambu
  ln -sfn ../resources /opt/b3d/www/bambu/resources
  echo "[b3d] bambu/resources alias created"
fi
# Upstream's device page asks for ../homepage/js/*.js which the tree does not ship.
# Fill that path so the Device tab setup page has its libraries.
[ -x /usr/local/bin/b3d-fix-site-refs.sh ] && /usr/local/bin/b3d-fix-site-refs.sh

if [ -d /opt/b3d/www/resources ]; then
  echo "[b3d] resources: $(ls /opt/b3d/www/resources/web 2>/dev/null | wc -l) web pages"
else
  echo "[b3d] WARNING: no resources/ - the app's own pages will 404"
fi

HTML=/opt/b3d/www/index.html
if [ -f "$HTML" ] && ! grep -q 'b3d-login-bridge.js' "$HTML"; then
  sed -i 's#<body\([^>]*\)>#<body\1><script src=b3d-login-bridge.js></script>#' "$HTML"
  echo "[b3d] login bridge injected"
fi

mkdir -p /run/b3d /var/lib/b3d/agents /opt/b3d/log
chmod 755 /run/b3d

# ── daemons ─────────────────────────────────────────────────────────────────
echo "[b3d] starting agentd"
# Supervision, because nothing else watches it.
#
# agentd was started once and then never monitored: its pid was not even collected into the
# wait set at the bottom, so if it died the container kept reporting healthy while the whole
# cloud path was gone (measured: pkill agentd left 0 processes, healthz still 200 from nginx,
# and every cloud call hung until someone restarted the container by hand).
#
# This loop restarts it if it exits. The socket is unlinked first: a stale unix socket makes
# bind() fail with EADDRINUSE, and the supervisor would otherwise respawn into an immediate
# crash loop. Backoff is capped so a genuinely broken plugin does not spin.
(
  backoff=1
  while :; do
    rm -f /run/b3d/agentd.sock
    B3D_LOGFILE=/opt/b3d/log/agentd.log /usr/local/bin/b3d-agentd \
      /run/b3d/agentd.sock /opt/b3d/plugin/libbambu_networking.so /var/lib/b3d/agents
    rc=$?
    echo "[b3d] agentd exited (rc=$rc); restarting in ${backoff}s"
    sleep "$backoff"
    [ "$backoff" -lt 30 ] && backoff=$((backoff * 2))
  done
) &
APID=$!

for i in $(seq 1 100); do [ -S /run/b3d/agentd.sock ] && break; sleep 0.2; done
if [ -S /run/b3d/agentd.sock ]; then echo "[b3d] agentd ready"; else echo "[b3d] agentd FAILED"; fi

echo "[b3d] starting gateway"
AGENTD_SOCK=/run/b3d/agentd.sock PORT=8200 node /opt/b3d/gateway.mjs &
GPID=$!

echo "[b3d] starting login callback server"
LOGIN_PORT=13618 GATEWAY_SOCK=http://127.0.0.1:8200 node /opt/b3d/login.mjs &
LPID=$!

# Access control. Without this the site is open to anyone who can reach the port,
# and the agent session directories (which can hold a signed-in token) never expire.
# Image host note: the app asks for oss-cdn.bambulab.com, which is gone - NXDOMAIN for
# the name, and 530 from the CDN even when forced to a live address, meaning the origin
# is not registered. A hosts entry was tried and does NOT work (measured: 530), so the
# rewrite happens in the page (b3d-login-bridge.js) where the URLs are visible. Nothing
# to do here; this comment exists so the next person does not retry the hosts idea.

echo "[b3d] starting admin"
mkdir -p /var/lib/b3d-admin
B3D_ADMIN_DATA=/var/lib/b3d-admin \
B3D_AGENTS_DIR=/var/lib/b3d/agents \
B3D_ADMIN_PORT=8300 \
B3D_ADMIN_USER="${B3D_ADMIN_USER:-admin}" \
B3D_ADMIN_PASS="${B3D_ADMIN_PASS:-}" \
node /opt/b3d/admin.mjs &
MPID=$!
for i in $(seq 1 20); do
  curl -s -o /dev/null -m 2 http://127.0.0.1:8300/admin/api/public && break
  sleep 0.5
done
if curl -s -o /dev/null -m 2 http://127.0.0.1:8300/admin/api/public; then
  echo "[b3d] admin ready"
else
  echo "[b3d] admin FAILED - nginx will refuse every request until it is up"
fi

echo "[b3d] starting nginx"
nginx -g 'daemon off;' &
NPID=$!

wait -n $APID $GPID $LPID $MPID $NPID
echo "[b3d] a daemon exited; shutting down"
kill $APID $GPID $LPID $NPID 2>/dev/null
wait 2>/dev/null
exit 1
