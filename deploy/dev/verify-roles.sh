#!/bin/bash
# Verify the two bugs the user hit: logout did nothing, and a new account got the
# admin panel. Both are answered here with a status code and a page body.
set -u
B=https://127.0.0.1:8098
A=/tmp/adm.txt; U=/tmp/usr.txt
rm -f $A $U

echo "=== 1. logout actually ends the session ==="
curl -sk -m 20 -c $A -o /dev/null -d "user=admin&pass=test123456" "$B/admin/login"
printf "  before logout, / -> "
curl -sk -m 40 -b $A -o /dev/null -w "%{http_code}\n" "$B/"
printf "  POST /admin/api/logout -> "
curl -sk -m 20 -b $A -c $A -o /dev/null -X POST -w "%{http_code} (want 204)\n" "$B/admin/api/logout"
printf "  after logout, / -> "
curl -sk -m 20 -b $A -o /dev/null -w "%{http_code} (want 302)\n" "$B/"
printf "  after logout, /admin -> "
curl -sk -m 20 -b $A -o /dev/null -w "%{http_code} (want 302)\n" "$B/admin"

echo
echo "=== 2. a new account does NOT get the admin panel ==="
curl -sk -m 20 -c $A -o /dev/null -d "user=admin&pass=test123456" "$B/admin/login"
curl -sk -m 20 -b $A -o /dev/null -X POST -H "content-type: application/json" \
  -d '{"user":"worker1","pass":"worker123456"}' "$B/admin/api/user"
curl -sk -m 20 -c $U -o /dev/null -d "user=worker1&pass=worker123456" "$B/admin/login"
printf "  worker /admin status -> "
curl -sk -m 20 -b $U -o /dev/null -w "%{http_code}\n" "$B/admin"
printf "  worker page has the admin switches? "
body=$(curl -sk -m 20 -b $U "$B/admin")
case "$body" in
  *"必须登录才能使用"*) echo "YES - still the admin panel (BAD)";;
  *"只有管理员"*) echo "NO - it is the restricted page (GOOD)";;
  *) echo "unexpected page";;
esac
printf "  worker can still open the app? "
curl -sk -m 60 -b $U -o /dev/null -w "%{http_code} (want 200)\n" "$B/"

echo
echo "=== 3. a non-admin cannot change switches even by calling the API ==="
printf "  worker POST /admin/api/state -> "
curl -sk -m 20 -b $U -o /dev/null -X POST -H "content-type: application/json" \
  -d '{"appEnabled":false}' -w "%{http_code} (want 403)\n" "$B/admin/api/state"
printf "  app still on? / -> "
curl -sk -m 40 -b $U -o /dev/null -w "%{http_code} (want 200)\n" "$B/"

echo
echo "=== 4. admin panel still works for admin ==="
printf "  admin /admin -> "
curl -sk -m 20 -b $A -o /dev/null -w "%{http_code} (want 200)\n" "$B/admin"
body2=$(curl -sk -m 20 -b $A "$B/admin")
case "$body2" in *"必须登录才能使用"*) echo "  admin sees the switches (GOOD)";; *) echo "  admin page looks wrong (BAD)";; esac