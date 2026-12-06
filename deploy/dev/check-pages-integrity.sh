#!/bin/bash
# Every page has resources (css/js/img). If one is missing the page loads but looks
# broken - and a 404 for a JS file shows up only in the console of whoever opens it.
# Walk each page and check its references resolve.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
S=root@192.168.100.211

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $S "bash -s" <<'REMOTE'
set -u
BASE=/opt/b3d/www/resources/web
echo "=== per-page referenced assets that are missing ==="
for d in "$BASE"/*/; do
  name=$(basename "$d")
  pages=$(ls "$d"*.html 2>/dev/null | head -1)
  [ -n "$pages" ] || continue
  miss=0
  total=0
  # pull src= and href= that are relative (no scheme, no leading slash)
  for ref in $(grep -ohE '(src|href)="[^"#]+"' "$pages" 2>/dev/null \
               | sed 's/.*="//; s/"$//' \
               | grep -vE '^(https?:|//|data:|javascript:|#|/)' | sort -u | head -20); do
    total=$((total+1))
    case "$ref" in
      ../*) cand="$d$ref" ;;
      *)    cand="$d$ref" ;;
    esac
    if [ ! -e "$cand" ] && [ ! -e "$d/../$ref" ]; then
      miss=$((miss+1))
      echo "  [$name] missing: $ref"
    fi
  done
  printf "  %-18s refs=%s missing=%s
" "$name" "$total" "$miss"
done
REMOTE
