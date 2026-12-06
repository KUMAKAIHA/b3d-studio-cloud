#!/bin/bash
# Real-browser verification on the serving host. No code-level claims: this
# launches headless Chromium, loads the page, waits for the wasm GUI to boot,
# and screenshots what actually rendered.
set -u
URL="${URL:-http://127.0.0.1:8100/}"
OUT="${OUT:-/tmp/b3dshot}"
mkdir -p "$OUT"
cd /opt/b3d-verify 2>/dev/null || { mkdir -p /opt/b3d-verify && cd /opt/b3d-verify; }

if [ ! -d node_modules/playwright ]; then
  echo "installing playwright (one time)..."
  npm init -y >/dev/null 2>&1
  npm i playwright@1.49.0 --no-audit --no-fund 2>&1 | tail -3
  npx playwright install chromium 2>&1 | tail -3
fi

cat > verify.mjs <<'JS'
import { chromium } from 'playwright';
const url = process.env.URL || 'http://127.0.0.1:8100/';
const out = process.env.OUT || '/tmp/b3dshot';
const errors = [];
const browser = await chromium.launch({ args: ['--no-sandbox','--use-gl=swiftshader','--enable-unsafe-swiftshader'] });
const page = await browser.newPage({ viewport: { width: 1600, height: 1000 } });
page.on('pageerror', e => errors.push('PAGEERROR: ' + e.message));
page.on('console', m => { if (m.type() === 'error') errors.push('CONSOLE: ' + m.text().slice(0,300)); });

console.log('goto', url);
await page.goto(url, { waitUntil: 'domcontentloaded', timeout: 120000 });

// The wasm module needs time to fetch 432 MB and start its threads.
console.log('waiting for wasm runtime...');
let ready = false;
for (let i = 0; i < 90; i++) {
  await page.waitForTimeout(2000);
  const st = await page.evaluate(() => ({
    hasCanvas: !!document.querySelector('canvas'),
    canvasCount: document.querySelectorAll('canvas').length,
    bodyLen: document.body ? document.body.innerHTML.length : 0,
    title: document.title,
  })).catch(() => ({}));
  if (i % 5 === 0) console.log('t=' + (i*2) + 's', JSON.stringify(st));
  if (st.canvasCount > 0) { ready = true; break; }
}

await page.waitForTimeout(8000);
const shot = out + '/slicer.png';
await page.screenshot({ path: shot, fullPage: false });
console.log('screenshot ->', shot);

const final = await page.evaluate(() => ({
  canvases: document.querySelectorAll('canvas').length,
  title: document.title,
  bodyLen: document.body ? document.body.innerHTML.length : 0,
})).catch(() => ({}));
console.log('FINAL ' + JSON.stringify(final));
console.log('READY=' + (ready ? 'yes' : 'no'));
console.log('ERRORS=' + errors.length);
errors.slice(0, 8).forEach(e => console.log('  ' + e));
await browser.close();
JS

URL="$URL" OUT="$OUT" node verify.mjs
echo "=== screenshot ==="
ls -la "$OUT"
echo VERIFY-DONE
