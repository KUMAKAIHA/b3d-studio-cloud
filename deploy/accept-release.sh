#!/bin/bash
# One-shot acceptance for a freshly published site.tar.gz.
#
# Asks the only question that matters: can this bundle's GUI reach the cloud?
# That needs THREE things, and five CI defects taught me to check all three:
#   1. the wasm carries the patched stub   (b3d_cloud symbols)
#   2. the page-side bridge is in the JS   (B3DCloud defined)
#   3. the bridge is wired to the socket   (/cloud in the JS)
set -u
TAR="${1:-/opt/b3d/site-cache/site.tar.gz}"
DIR=/tmp/acc; rm -rf $DIR; mkdir -p $DIR
ok=0
bad=0
# grep -c prints "0" AND exits 1, so "|| echo 0" appends a second line. Always
# normalise the count to a single integer before comparing.
count() { local n; n=$(grep -c "$1" "$2" 2>/dev/null); echo "${n:-0}" | head -1 | tr -d '[:space:]'; }
chk() {
  local got="${2//[!0-9]/}"; got="${got:-0}"; local want="$3"
  if [ "$want" = "gt0" ]; then
    if [ "$got" -gt 0 ]; then echo "  PASS  $1 ($got)"; ok=$((ok+1));
    else echo "  FAIL  $1 (got $got, want >0)"; bad=$((bad+1)); fi
  else
    if [ "$got" -eq "$want" ] 2>/dev/null; then echo "  PASS  $1 ($got)"; ok=$((ok+1));
    else echo "  FAIL  $1 (got $got, want $want)"; bad=$((bad+1)); fi
  fi
}

echo "=== unpack ==="
tar -xzf "$TAR" -C $DIR 2>/dev/null || { echo "FAIL: cannot unpack"; exit 1; }
# Must match what wasm.yml packages (site/index.html, .js, .wasm, .data). A bundle
# missing .data or index.html loads nothing, and checking only two of the four would
# have let that through.
for f in bambustudio.wasm bambustudio.js bambustudio.data index.html; do
  [ -f $DIR/$f ] || { echo "FAIL: missing $f"; exit 1; }
done
echo "  wasm $(stat -c%s $DIR/bambustudio.wasm) bytes"
echo "  js   $(stat -c%s $DIR/bambustudio.js) bytes"

echo
echo "=== 1. patched stub in the wasm ==="
# Look for the names the stub TABLE exposes, not the C++ identifiers.
# b3d_cloud_* are function names inside lan_printer_agent.cpp; the compiler inlines them
# into the lookup table and they never survive as strings. Measured on a correctly patched
# bundle (release wasm-20261207-023206-061f2bc):
#   b3d_cloud                    -> 0    (my old check: a false negative on a good bundle)
#   bambu_network_               -> 130
#   bambu_network_connect_server -> 1
#   bambu_network_change_user    -> 1
#   bambu_network_send_message   -> 2
CLOUD=$(strings $DIR/bambustudio.wasm 2>/dev/null | grep -c bambu_network_)
CLOUD=$((CLOUD + 0))
chk "bambu_network_ symbols" "$CLOUD" gt0

echo "=== 2. page-side bridge in the JS ==="
B3DC=$(count 'B3DCloud' $DIR/bambustudio.js)
chk "B3DCloud defined" "$B3DC" gt0

echo "=== 3. bridge points at the cloud socket ==="
SOCK=$(count '/cloud' $DIR/bambustudio.js)
chk "socket path present" "$SOCK" gt0

echo "=== 4. cloud call entry reachable from JS ==="
ENTRY=$(count 'b3d_lan_incoming' $DIR/bambustudio.js)
chk "b3d_lan_incoming export" "$ENTRY" gt0

echo "=== 5. the app's own web pages are in the bundle ==="
if [ -d $DIR/resources/web ]; then
  PAGES=$(ls $DIR/resources/web | wc -l)
  echo "  resources/web: $PAGES pages"
  [ "$PAGES" -ge 10 ] && echo "  PASS  page count" || { echo "  FAIL  too few pages ($PAGES)"; bad=$((bad+1)); }
  for f in homepage3/home.html device_page/dist/index.html; do
    if [ -f "$DIR/resources/web/$f" ]; then echo "  PASS  $f"; else echo "  FAIL  missing $f"; bad=$((bad+1)); fi
  done
else
  echo "  FAIL  no resources/web - every wxWebView page will 404"
  bad=$((bad+1))
fi

echo "=== 6. favicon (browsers ask unconditionally) ==="
[ -f $DIR/favicon.ico ] && echo "  PASS  favicon.ico" || { echo "  note  no favicon (cosmetic 404)"; }

echo "=== 7. the export that blanks the GUI ==="
# Correction: I previously required t-isolation.html and t-worker.js here and in the
# workflow, on the theory that their absence blanked the GUI. They are not build
# output at all - t-isolation.html is a SharedArrayBuffer diagnostic page I wrote and
# left in a host mount, and requiring them failed every honest build.
#
# The real cause of the blank GUI was the wasm exporting
# bambu_network_get_user_nickname: the name is absent from the whole BambuStudio
# source tree, nothing calls it, and exporting it made start-up die with
# "RuntimeError: function signature mismatch" - 2 canvases instead of 36. That is the
# thing worth refusing.
NICK=$(strings $DIR/bambustudio.wasm 2>/dev/null | grep -c "bambu_network_get_user_nickname")
NICK=$((NICK + 0))
if [ "$NICK" -eq 0 ]; then
  echo "  PASS  get_user_nickname not exported"
else
  echo "  FAIL  get_user_nickname is exported ($NICK) - start-up dies with a signature mismatch"; bad=$((bad+1))
fi

echo
echo "=== detail: what the wasm strings actually say ==="
strings $DIR/bambustudio.wasm 2>/dev/null | grep b3d_cloud | head -4 | sed 's/^/    /'

echo
if [ $bad -eq 0 ]; then
  echo "RESULT: READY ($ok checks passed)"
  exit 0
else
  echo "RESULT: NOT READY ($bad failed, $ok passed)"
  exit 2
fi
