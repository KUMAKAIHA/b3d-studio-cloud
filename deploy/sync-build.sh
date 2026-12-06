#!/bin/bash
# Move the built wasm bundle from the build host (202) to the serving host (211).
# Run ON the build host; it pushes to the target.
set -eu
SRC="${SRC:-/opt/b3dwork/bgui}"
DST_HOST="${DST_HOST:-192.168.100.211}"
DST="${DST:-/opt/b3d/www}"
KEY="${SSH_KEY:?set SSH_KEY to the private key path}"
PORT="${SSH_PORT:-22022}"

echo "=== $SRC -> $DST_HOST:$DST ==="
ssh -i "$KEY" -p "$PORT" -o StrictHostKeyChecking=no root@$DST_HOST "mkdir -p $DST"
rsync -a --info=progress2 -e "ssh -i $KEY -p $PORT -o StrictHostKeyChecking=no" \
  "$SRC/bambustudio.html" "$SRC/bambustudio.js" "$SRC/bambustudio.wasm" "$SRC/bambustudio.data" \
  root@$DST_HOST:$DST/
ssh -i "$KEY" -p "$PORT" -o StrictHostKeyChecking=no root@$DST_HOST "cd $DST && mv bambustudio.html index.html && ls -la"
echo SYNC-OK
