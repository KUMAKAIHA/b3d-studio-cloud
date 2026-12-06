#!/bin/bash
# Deploy the newest wasm Release with no bind mount: the container fetches its
# own GUI. This is the end state of the pipeline.
set -u
PORT="${PORT:-8140}"
REPO=KUMAKAIHA/b3d-studio-cloud
TOKEN=$(cat /tmp/ghtoken 2>/dev/null)

echo "=== find the newest site.tar.gz asset ==="
TAG=$(curl -s -H "Authorization: token $TOKEN" "https://api.github.com/repos/$REPO/releases?per_page=20" | grep -o '"tag_name": *"[^"]*"' | head -1 | cut -d'"' -f4)
echo "  tag: ${TAG:-<none>}"

ASSET_ID=""
if [ -n "${TAG:-}" ]; then
  ASSET_ID=$(curl -s -H "Authorization: token $TOKEN" "https://api.github.com/repos/$REPO/releases/tags/$TAG" | grep -o '"id": *[0-9]*,' | head -1)
fi

if [ -z "${TAG:-}" ]; then
  echo "  no release yet -> falling back to the mounted bundle"
  exec bash /opt/deploy-release.sh
fi

echo "=== download the bundle locally ==="
mkdir -p /opt/b3d/site-cache
if [ ! -s /opt/b3d/site-cache/site.tar.gz ]; then
  curl -sL -H "Authorization: token $TOKEN" -H "Accept: application/octet-stream" \
    "https://api.github.com/repos/$REPO/releases/assets/$ASSET_ID" \
    -o /opt/b3d/site-cache/site.tar.gz
fi
ls -la /opt/b3d/site-cache/site.tar.gz

echo "=== serve it so the container can fetch without a token ==="
pkill -f "http.server 8903" 2>/dev/null
cd /opt/b3d/site-cache && nohup python3 -m http.server 8903 --bind 0.0.0.0 >/tmp/site-srv.log 2>&1 &
sleep 2
curl -s -o /dev/null -w "  served=%{http_code} bytes=%{size_download}\n" http://192.168.100.211:8903/site.tar.gz

SITE_URL=http://192.168.100.211:8903/site.tar.gz PORT=$PORT bash /opt/deploy-release.sh