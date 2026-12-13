#!/bin/bash
export MSYS_NO_PATHCONV=1
# Verify that writes to the host's www path actually reach the container.
#
# Why this gate exists: on the test host the container bind-mounts /opt/b3d/adm/www, so writing there
# changes what it serves. On the production host the container mounts a docker VOLUME at /opt/b3d/www and
# the host directory of the same name is a separate copy made once at container creation. Writing to it
# changes nothing the container reads - while every check deploy-bundle.sh performs still passes, because
# they all inspect the host path. The failure would be silent: 'deploy succeeded, bundle unchanged'.
#
# Only a write distinguishes the two cases.
#
# Paths are looked up per host rather than passed as arguments, because this shell rewrites arguments
# that look like unix paths into Windows ones before the script sees them (observed: /opt/b3d/www arrives
# as C:\Users\...\opt\b3d\www). A gate that fails for a reason unrelated to what it checks is worse
# than no gate, so the layout is kept inside the script where nothing can rewrite it.
#
# Usage: bash deploy/check-www-reachable.sh <host>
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

# Layout per host, kept here so no argument rewriting can touch it.
case "$HOST" in
  192.168.100.202) C=b3d-adm;     WWW=/opt/b3d/adm/www ;;
  192.168.100.211) C=b3d-cloud;   WWW=/opt/b3d/www ;;
  *) echo "  unknown host $HOST - add its layout to this script first"; exit 2 ;;
esac
CWWW=/opt/b3d/www

SSH() { MSYS_NO_PATHCONV=1 ssh -i "$KEY" -p 22022 -o BatchMode=yes -o StrictHostKeyChecking=no "root@$HOST" "$@"; }

echo "== target: $HOST  container=$C  host path=$WWW  in-container=$CWWW"
echo "== mount type =="
SSH "docker inspect '$C' --format '{{range .Mounts}}{{.Type}} {{.Source}} -> {{.Destination}}{{\"\\n\"}}{{end}}' 2>/dev/null | grep -i www | sed 's/^/  /'"

echo "== probe: write on the host, read in the container =="
PROBE=".b3d-probe-$$"
SSH "echo probe > '$WWW/$PROBE' 2>/dev/null" > /dev/null 2>&1 || true
seen=$(SSH "docker exec '$C' test -f '$CWWW/$PROBE' && echo YES || echo NO")
SSH "rm -f '$WWW/$PROBE'" > /dev/null 2>&1 || true
SSH "docker exec '$C' rm -f '$CWWW/$PROBE'" > /dev/null 2>&1 || true

if [ "$seen" = "YES" ]; then
  echo "  marker visible in the container: YES"
  echo "  ==> OK: writes reach the container. deploy/rollback scripts are valid on this host."
  exit 0
fi

echo "  marker visible in the container: NO"
echo
echo "  ==> BLOCKER: '$WWW' is not what the container serves."
echo "      A deploy would stage, verify, swap and restart, every check would pass, and the served"
echo "      bundle would not change. Same for rollback. Fix one of these before deploying:"
echo "        - recreate the container with a bind mount: -v /opt/b3d/www:/opt/b3d/www"
echo "        - or point the deploy scripts at the volume's real path"
exit 1