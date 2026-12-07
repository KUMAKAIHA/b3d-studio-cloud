#!/bin/bash
# Verify the access control actually holds. Every line states what is expected,
# so a wrong number reads as a failure rather than as noise.
set -u
B=https://127.0.0.1:8098
C=/tmp/ck.txt
rm -f $C

echo "=== 1. unauthenticated requests must NOT be served ==="
for p in / /bambustudio.wasm /bambu/resources/web/homepage3/home.html; do
  printf "  %-46s " "$p"
  curl -sk -m 20 -o /dev/null -w "%{http_code} (want 302)\n" "$B$p"
done

echo
echo "=== 2. the login page itself must be reachable ==="
printf "  %-46s " "/login"
curl -sk -m 20 -o /dev/null -w "%{http_code} (want 200)\n" "$B/login"

echo
echo "=== 3. public switch state (no session needed) ==="
curl -sk -m 20 "$B/admin/api/public"
echo

echo
echo "=== 4. wrong password must be rejected ==="
curl -sk -m 20 -o /dev/null -w "  bad password -> %{http_code}, redirect to %{redirect_url}\n" \
  -d "user=admin&pass=wrong" "$B/admin/login"

echo
echo "=== 5. correct password opens the app ==="
curl -sk -m 20 -c $C -o /dev/null -w "  login   -> %{http_code}, redirect to %{redirect_url}\n" \
  -d "user=admin&pass=test123456" "$B/admin/login"
printf "  %-46s " "/ now"
curl -sk -m 60 -b $C -o /dev/null -w "%{http_code} (want 200)\n" "$B/"
printf "  %-46s " "/bambustudio.wasm now"
curl -sk -m 120 -b $C -o /dev/null -w "%{http_code} %{size_download}B (want 200)\n" "$B/bambustudio.wasm"

echo
echo "=== 6. the admin panel is session-protected ==="
printf "  %-46s " "/admin without cookie"
curl -sk -m 20 -o /dev/null -w "%{http_code} (want 302)\n" "$B/admin"
printf "  %-46s " "/admin with cookie"
curl -sk -m 20 -b $C -o /dev/null -w "%{http_code} (want 200)\n" "$B/admin"

echo
echo "=== 7. the app switch is enforced server-side ==="
curl -sk -m 20 -b $C -o /dev/null -X POST -H "content-type: application/json" \
  -d "{\"appEnabled\":false}" "$B/admin/api/state"
printf "  %-46s " "/ with app switched OFF"
curl -sk -m 20 -b $C -o /dev/null -w "%{http_code} (want 503)\n" "$B/"
curl -sk -m 20 -b $C -o /dev/null -X POST -H "content-type: application/json" \
  -d "{\"appEnabled\":true}" "$B/admin/api/state"
printf "  %-46s " "/ with app switched back ON"
curl -sk -m 60 -b $C -o /dev/null -w "%{http_code} (want 200)\n" "$B/"

echo
echo "=== 8. the reaper runs ==="
curl -sk -m 30 -b $C -X POST "$B/admin/api/reap"
echo