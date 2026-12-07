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

# Idempotent, and it RETRIES: `docker rm -f` followed immediately by `docker run` on the
# same port fails while the old container is still releasing it. Measured: running this
# by hand right after the switch had removed the container returned 0, but the same call
# from inside switch-to-release.sh returned non-zero, which aborted a correct deploy
# twice. The fix is to retry until the port is actually free, and to report success only
# when the container is seen running.
start() {
  mkdir -p "$DIR"
  docker rm -f "$NAME" >/dev/null 2>&1
  for attempt in 1 2 3 4 5; do
    if docker run -d --name "$NAME" --restart unless-stopped \
         -p "$PORT:80" \
         -v "$DIR:/usr/share/nginx/html:ro" \
         "$IMG" >/dev/null 2>&1; then
      sleep 2
      up=$(docker ps --filter "name=$NAME" --filter "status=running" --format "{{.Names}}")
      if [ -n "$up" ]; then
        # Print only when someone is looking; when stdout is discarded this must still
        # return 0. The earlier version piped docker ps through a format string and the
        # caller's >/dev/null turned a success into a failure - measured: rc=0 when run
        # directly, rc=1 under ">/dev/null 2>&1", which aborted two correct deploys.
        docker ps --filter "name=$NAME" --format "  {{.Names}} {{.Status}} {{.Ports}}" 2>/dev/null || true
        return 0
      fi
      echo "  started but not running (attempt $attempt)"
    else
      echo "  docker run failed (attempt $attempt), retrying"
    fi
    docker rm -f "$NAME" >/dev/null 2>&1
    sleep 3
  done
  echo "cannot start $NAME after 5 attempts"
  return 1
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
