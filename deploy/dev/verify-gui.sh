#!/bin/bash
# After fixing the B3DLan shim, does the GUI come back? Count what the desktop has:
# 7 sidebar entries, and a populated body.
set -u
B=https://192.168.100.202:8098
C=/tmp/g.txt; rm -f $C
curl -sk -m 20 -c $C -o /dev/null -d "user=admin&pass=test123456" "$B/admin/login"
TOK=$(grep b3d_sid $C | awk "{print \$7}")

echo "=== open the app, wait, then read the sidebar and body ==="
html=$(curl -s -m 240 -X POST -H "Content-Type: application/json" \
  -d "{\"url\":\"$B/\",\"setExtraHTTPHeaders\":{\"Cookie\":\"b3d_sid=$TOK\"},\"gotoOptions\":{\"waitUntil\":\"domcontentloaded\",\"timeout\":180000},\"waitFor\":50000}" \
  "http://127.0.0.1:9222/content" 2>/dev/null)

echo -n "  canvas count: "
printf "%s" "$html" | grep -o "<canvas" | wc -l
echo "  sidebar entries the desktop shows:"
for k in 模型库 近期打开文件 在线模型 MakerLab 创客宝库 打印历史 使用引导; do
  if printf "%s" "$html" | grep -q "$k"; then echo "    yes  $k"; else echo "    NO   $k"; fi
done
echo "  page size: $(printf "%s" "$html" | wc -c) bytes"

echo
echo "=== is B3DLan defined in the served script? ==="
curl -sk -m 20 -b $C "$B/lan-printer-link.js" 2>/dev/null | grep -c "var B3DLan" | sed "s/^/  bootstrap var: /"