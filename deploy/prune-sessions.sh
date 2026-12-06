#!/bin/bash
# Delete stale session directories - carefully.
#
# The risk is deleting a directory a live child is using. Two independent guards:
#   1. only directories whose newest file is older than the cutoff (a live session
#      keeps writing its log, so it can never look stale)
#   2. an allow-list floor: never remove the highest-numbered slot, because the
#      allocator only moves forward and that is where a new session will land
#
# Runs at boot, not per connection, so steady state costs nothing.
#
#   prune-sessions.sh [days] [agents_dir] [--dry-run]
set -u
DAYS="${1:-7}"
AGENTS="${2:-/var/lib/b3d/agents}"
DRY=0
[ "${3:-}" = "--dry-run" ] && DRY=1

[ -d "$AGENTS" ] || { echo "no agents dir at $AGENTS"; exit 0; }

NOW=$(date +%s)
CUTOFF=$(( NOW - DAYS * 86400 ))
removed=0
kept=0

HIGHEST=$(ls "$AGENTS" 2>/dev/null | grep -E "^s[0-9]+$" | sort | tail -1)
echo "  highest slot: ${HIGHEST:-none}"

for d in "$AGENTS"/s*; do
  [ -d "$d" ] || continue
  name=$(basename "$d")
  if [ "$name" = "$HIGHEST" ]; then
    echo "  keep $name (highest slot, allocator will resume here)"
    kept=$((kept+1)); continue
  fi
  newest=$(find "$d" -type f -printf "%T@\n" 2>/dev/null | sort -n | tail -1)
  if [ -z "$newest" ]; then kept=$((kept+1)); continue; fi
  newest=${newest%.*}
  if [ "$newest" -lt "$CUTOFF" ]; then
    age=$(( (NOW - newest) / 86400 ))
    if [ "$DRY" = "1" ]; then
      echo "  would remove $name (idle ${age}d)"
    else
      rm -rf "$d" && echo "  removed $name (idle ${age}d)"
    fi
    removed=$((removed+1))
  else
    kept=$((kept+1))
  fi
done

echo "  cutoff=${DAYS}d removed=$removed kept=$kept"