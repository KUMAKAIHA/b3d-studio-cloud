#!/bin/bash
export MSYS_NO_PATHCONV=1
# Print the host path that actually backs the container's /opt/b3d/www, and whether writes there reach it.
#
# Why this exists: a container can mount its site directory two ways and they are not interchangeable.
#   bind   /some/host/dir -> /opt/b3d/www     writes to /some/host/dir ARE served
#   volume <name>        -> /opt/b3d/www      the host dir of that name is a SEPARATE stale copy;
#                                             only the volume's _data path is served
#
# On the production host it is a volume, and /opt/b3d/www is that stale copy - the directory name an
# operator would naturally use. Deploying there changes nothing the container reads, silently.
#
# This resolves the backing path and proves it with a write, so a deploy can target the right directory
# instead of guessing. Read-only apart from one probe file that is removed immediately.
#
# Usage: bash deploy/find-served-path.sh <host>
set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/.." && pwd)
WS=$(cd "$REPO/.." && pwd)
to_win() {
  case "$1" in
    /[a-zA-Z]/*) printf '%s:/%s\n' "$(printf '%s' "$1" | cut -c2 | tr 'a-z' 'A-Z')" "$(printf '%s' "$1" | cut -c4-)" ;;
    *) printf '%s\n' "$1" ;;
  esac
}
KEY=$(to_win "${B3D_SSH_KEY:-$WS/.secrets/forxshell}")
HOST="${1:-192.168.100.211}"

[ -f "$KEY" ] || { echo "key not found: $KEY" >&2; exit 2; }

# Layout per host: this shell rewrites unix-looking arguments before the script sees them, so the
# container name and destination are kept here rather than passed in.
case "$HOST" in
  192.168.100.202) C=b3d-adm;   DEST=/opt/b3d/www ;;
  192.168.100.211) C=b3d-cloud; DEST=/opt/b3d/www ;;
  *) echo "unknown host $HOST" >&2; exit 2 ;;
esac

SSH() { MSYS_NO_PATHCONV=1 ssh -i "$KEY" -p 22022 -o BatchMode=yes -o StrictHostKeyChecking=no "root@$HOST" "$@"; }

echo "== host $HOST, container $C, destination $DEST"

echo "== mount entry =="
mnt=$(SSH "docker inspect '$C' --format '{{range .Mounts}}{{if eq .Destination \"$DEST\"}}{{.Type}}|{{.Source}}{{end}}{{end}}'")
type="${mnt%%|*}"; src="${mnt#*|}"
echo "  type: $type"
echo "  source: $src"

if [ "$type" = "bind" ]; then
  served="$src"
elif [ "$type" = "volume" ]; then
  # a named volume's real path is under /var/lib/docker/volumes/<name>/_data; .Source is that already
  served="$src"
else
  echo "  unrecognised mount type '$type' - refusing to guess" >&2
  exit 2
fi

echo "== prove it with a write =="
P=".b3d-served-$$"
SSH "echo probe > '$served/$P'" > /dev/null 2>&1 || true
inContainer=$(SSH "docker exec '$C' test -f '$DEST/$P' && echo YES || echo NO")
SSH "rm -f '$served/$P'" > /dev/null 2>&1 || true
SSH "docker exec '$C' rm -f '$DEST/$P'" > /dev/null 2>&1 || true

if [ "$inContainer" != "YES" ]; then
  echo "  writing to '$served' did NOT appear in the container - refusing to report a path" >&2
  exit 1
fi
echo "  writes to this path are served: YES"
echo
echo "  SERVED_PATH=$served"
echo "  USE: B3D_WWW=$served  (with deploy-bundle.sh / rollback-bundle.sh / prune-bundles.sh)"