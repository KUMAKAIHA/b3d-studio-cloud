#!/bin/bash
# Add the host's own name to the certificate SAN.
#
# Current cert covers 127.0.0.1 and 192.168.100.211 only. The machine is called
# "printer", so https://printer:8140/ fails the name check even after trusting the
# cert (SAN must match the URL you actually type). Regenerate with every name that
# is plausibly used.
set -u
HOST_IP=${HOST_IP:-192.168.100.211}
HOST_NAME=${HOST_NAME:-printer}
DIR=/etc/nginx/b3d-tls

echo "=== current ==="
openssl x509 -in $DIR/server.crt -noout -subject 2>/dev/null
openssl x509 -in $DIR/server.crt -noout -text 2>/dev/null | grep -A1 'Subject Alternative Name' | tail -1

echo "=== regenerate with IP + hostname + localhost ==="
mkdir -p $DIR
openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
  -keyout $DIR/server.key -out $DIR/server.crt \
  -subj "/CN=$HOST_NAME" \
  -addext "subjectAltName=DNS:localhost,DNS:$HOST_NAME,IP:127.0.0.1,IP:$HOST_IP" 2>/dev/null
chmod 600 $DIR/server.key

echo "=== new ==="
openssl x509 -in $DIR/server.crt -noout -subject -dates
openssl x509 -in $DIR/server.crt -noout -text | grep -A1 'Subject Alternative Name' | tail -1
openssl x509 -in $DIR/server.crt -noout -fingerprint -sha256

echo "=== reload nginx (container mounts this dir) ==="
docker exec b3d-cloud nginx -s reload 2>&1 | tail -2 || docker restart b3d-cloud >/dev/null
sleep 3

echo "=== both names now verify ==="
for u in "https://$HOST_IP:8140/healthz" "https://$HOST_NAME:8140/healthz" "https://localhost:8140/healthz"; do
  code=$(curl -s -o /dev/null -w '%{http_code}' --cacert $DIR/server.crt "$u" 2>/dev/null || echo 000)
  echo "  $u -> $code (verified against our own CA)"
done
