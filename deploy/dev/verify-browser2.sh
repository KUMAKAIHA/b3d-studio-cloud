#!/bin/bash
# Verify with a browser that actually supports JSPI.
# The build imports WebAssembly.Suspending (JSPI) and errors out on anything
# older: Chromium 137+. Playwright's bundled 131 is too old, so use a real
# Chrome/Chromium from the distro or a downloaded stable build.
set -u
URL="${URL:-http://127.0.0.1:8100/}"
OUT="/tmp/b3dshot"
mkdir -p "$OUT"
cd /opt/b3d-verify

# Try to obtain a modern Chromium: playwright channel, else download stable.
echo "=== looking for a JSPI-capable browser ==="
node -e "
const {chromium}=require('playwright');
(async()=>{
  for (const opt of [{channel:'chrome'},{channel:'chromium'},{channel:'msedge'}]) {
    try { const b = await chromium.launch({...opt, args:['--no-sandbox']});
          const v = b.version(); console.log(JSON.stringify(opt)+' -> '+v); await b.close(); }
    catch(e){ console.log(JSON.stringify(opt)+' -> unavailable'); }
  }
})();
" 2>&1 | tail -5

echo "=== attempt: install newer playwright build ==="
npm i playwright@latest --no-audit --no-fund 2>&1 | tail -2
npx playwright install chromium 2>&1 | tail -3

node -e "
const {chromium}=require('playwright');
(async()=>{ const b=await chromium.launch({args:['--no-sandbox']}); console.log('BUNDLED-VERSION='+b.version()); await b.close(); })();
" 2>&1 | tail -3
