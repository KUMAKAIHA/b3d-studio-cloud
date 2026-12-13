#!/bin/bash
# Pre-upgrade provenance gate. READ-ONLY.
#
# On 211 the compose file declares ghcr.io/...:latest (container_name b3d-cloud) while the running
# container comes from a LOCAL image and carries no compose project label. Compose does not
# recognise it, so 'docker compose up -d' would attempt a SECOND container with the same name and an
# already-bound port instead of updating the live one.
#
# Usage: bash deploy/check-target-provenance.sh [host]
# Env:   B3D_CONTAINER (default b3d-cloud), B3D_SSH_KEY (default resolved from this script)
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/.." && pwd)
KEY=${B3D_SSH_KEY:-$REPO/../.secrets/forxshell}
HOST=${1:-192.168.100.211}
C=${B3D_CONTAINER:-b3d-cloud}

[ -f "$KEY" ] || { echo "  key not found: $KEY"; echo "  NO VERDICT GIVEN"; exit 2; }

run() { ssh -i "$KEY" -p 22022 -o BatchMode=yes -o StrictHostKeyChecking=no "root@$HOST" "$1" 2>/dev/null | tr -d '\r'; }

img=$(run "docker inspect '$C' --format '{{.Config.Image}}'")
sha=$(run "docker inspect '$C' --format '{{.Image}}'" | cut -c1-19)
proj=$(run "docker inspect '$C' --format '{{index .Config.Labels \"com.docker.compose.project\"}}'")
ports=$(run "docker port '$C'" | sort -u | tr '\\n' ' ')

if [ -z "$img" ] && [ -z "$sha" ]; then
  echo "  could not read '$C' on $HOST - no image or sha returned"
  echo "  NO VERDICT GIVEN"
  exit 2
fi

echo "  container       : $C"
echo "  image           : $img"
echo "  running sha     : $sha"
echo "  compose project : ${proj:-(none)}"
echo "  published       : $ports"

if [ -z "$proj" ]; then
  echo
  echo "  VERDICT: NOT compose-managed."
  echo "  'docker compose up -d' would not update this container; it would attempt a second one with"
  echo "  the same name and an already-bound port. Upgrade explicitly: back up the volume, replace its"
  echo "  contents, restart the existing container."
  exit 1
fi
echo "  VERDICT: compose-managed, 'up -d' is safe"
exit 0