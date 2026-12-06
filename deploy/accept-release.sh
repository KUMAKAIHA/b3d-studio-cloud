#!/bin/bash
# One-shot acceptance for a freshly published site.tar.gz.
# Answers the only question that matters: does this bundle's GUI call the cloud?
set -u
TAR="${1:-/opt/b3d/site-cache/site.tar.gz}"
DIR=/tmp/acc; rm -rf $DIR; mkdir -p $DIR

echo "=== unpack ==="
tar -xzf "$TAR" -C $DIR 2>/dev/null || { echo "FAIL: cannot unpack"; exit 1; }
ls -la $DIR | head -8

echo
echo "=== 1. is the wasm the patched one? ==="
if [ ! -f $DIR/bambustudio.wasm ]; then echo "  FAIL: no bambustudio.wasm"; exit 1; fi
SZ=$(stat -c%s $DIR/bambustudio.wasm)
echo "  size: $SZ bytes  (stock build was 64,009,438)"
CLOUD=$(strings $DIR/bambustudio.wasm 2>/dev/null | grep -c b3d_cloud || echo 0)
echo "  b3d_cloud symbols: $CLOUD   (stock = 0)"
if [ "$CLOUD" -gt 0 ]; then echo "  PATCHED"; else echo "  STOCK-UNPATCHED"; fi

echo
echo "=== 2. are the cloud entry points exported to JS? ==="
for sym in b3d_lan_incoming b3d_cloud; do
  n=$(strings $DIR/bambustudio.js 2>/dev/null | grep -c "$sym" || echo 0)
  echo "  js mentions $sym: $n"
done

echo
echo "=== 3. sizes sane? ==="
for f in bambustudio.js bambustudio.wasm bambustudio.data; do
  [ -f $DIR/$f ] && echo "  $f $(stat -c%s $DIR/$f)"
done

echo
echo "=== 4. verdict ==="
if [ "$CLOUD" -gt 0 ]; then
  echo "  READY: this bundle can drive the cloud path. Deploy it."
  exit 0
else
  echo "  NOT READY: bundle is the stock stub; the GUI will still log"
  echo "  'can not find function bambu_network_*' ~20 times per boot."
  exit 2
fi
