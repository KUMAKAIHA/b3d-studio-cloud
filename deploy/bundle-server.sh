#!/bin/bash
# Serve release bundles from a container that comes back with docker, because the
# app container fetches its GUI from that URL at boot.
#
# A python http.server started over ssh dies with the session - that happened
# twice in earlier rounds and would turn a container restart into an outage.
#
#   bundle-server.sh start|stop|status
set -u
PORT="${PORT:-8903}"
NAME=b3d-bundles
DIR=/opt/b3d/bundles
IMG=nginx:alpine

start() {
  mkdir -p "$DIR"
  docker rm -f "$NAME" >/dev/null 2>&1
  docker run -d --name "$NAME" --restart unless-stopped \
    -p "$PORT:80" \
    -v "$DIR:/usr/share/nginx/html:ro" \
    "$IMG" >/dev/null || { echo "cannot start $NAME"; return 1; }
  sleep 2
  docker ps --filter "name=$NAME" --format '  {{.Names}} {{.Status}} {{.Ports}}'
}

status() {
  docker ps --filter "name=$NAME" --format '  {{.Names}} {{.Status}} {{.Ports}}' || true
  echo "  published files:"
  ls -la "$DIR" 2>/dev/null | tail -n +4 | sed 's/^/    /'
  echo "  reachable:"
  for f in $(ls "$DIR" 2>/dev/null); do
    printf "    %-30s " "$f"
    curl -s -o /dev/null -w '%{http_code} %{size_download}\n' "http://127.0.0.1:$PORT/$f"
  done
}

case "${1:-status}" in
  start)  start ;;
  stop)   docker rm -f "$NAME" >/dev/null 2>&1; echo "  stopped" ;;
  status) status ;;
  *) echo "usage: $0 start|stop|status"; exit 2 ;;
esac
