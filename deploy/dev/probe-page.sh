#!/bin/bash
# The GUI does not start. Get the actual error from the browser instead of guessing.
set -u
B=https://192.168.100.202:8098
C=/tmp/e.txt; rm -f $C
curl -sk -m 20 -c $C -o /dev/null -d "user=admin&pass=test123456" "$B/admin/login"
TOK=$(grep b3d_sid $C | awk "{print \$7}")

# browserless /function runs JS in the page and returns the value - no CDP needed.
curl -s -m 200 -X POST -H "Content-Type: application/json" \
  -d "{\"code\":\"async () => { const r = await fetch(\x27/data:text/plain,x\x27).catch(e=>({ok:false,err:String(e)})); return { canvases: document.querySelectorAll(\x27canvas\x27).length, hasModule: typeof Module, hasWx: typeof window.wx, hasB3DCloud: typeof window.B3DCloud, hasB3DLan: typeof window.B3DLan, hasLogin: typeof window.b3dCloudLogin, bodyLen: (document.body.innerText||\x27\x27).length, title: document.title }; }\",\"context\":{}}]}" \
  "http://127.0.0.1:9222/function" 2>/dev/null | head -c 800
echo