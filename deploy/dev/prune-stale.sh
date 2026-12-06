#!/bin/bash
# Remove caches that are superseded, keep one rollback bundle, and re-verify that
# the running deployment is untouched.
#
# Lesson from earlier rounds: 211 sits at 78% and every manual transfer left a copy
# behind. Those copies are not rollback points once a newer one exists - they are
# just disk.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
S=root@192.168.100.211

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $S "bash -s" <<'REMOTE'
set -u
echo "=== before ==="
df -h / | tail -1

echo
echo "=== keep exactly one bundle: the current site, tarred ==="
KEEP=/opt/b3d/rollback
mkdir -p $KEEP
if [ ! -f $KEEP/site.tar.gz ]; then
  tar -czf $KEEP/site.tar.gz -C /opt/b3d/www . 2>/dev/null
  echo "  wrote $KEEP/site.tar.gz ($(du -h $KEEP/site.tar.gz | cut -f1))"
else
  echo "  rollback bundle already present ($(du -h $KEEP/site.tar.gz | cut -f1))"
fi

echo
echo "=== drop the redundant copies ==="
for d in /opt/b3d/site-cache /opt/b3d/site-serve; do
  [ -d "$d" ] && { sz=$(du -sh "$d" | cut -f1); rm -rf "$d"; echo "  removed $d ($sz)"; }
done
for f in /tmp/r.tgz /tmp/res.tgz /tmp/site.tar.gz /tmp/res.b64; do
  [ -f "$f" ] && { sz=$(du -h "$f" | cut -f1); rm -f "$f"; echo "  removed $f ($sz)"; }
done

echo
echo "=== after ==="
df -h / | tail -1
ls -la $KEEP

echo
echo "=== deployment untouched? ==="
for p in / /favicon.ico /bambustudio.wasm /cloud-login/status /healthz; do
  printf "  %-22s " "$p"; curl -sk -o /dev/null -w '%{http_code}\n' "https://127.0.0.1:8140$p"
done
echo "  resources web pages: $(ls /opt/b3d/www/resources/web 2>/dev/null | wc -l)"
REMOTE
