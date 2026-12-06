// Capture everything the browser says: console, page errors, failed requests,
// and the Module state, so we learn why the wasm runtime never initialises.
import { chromium } from 'playwright';

const url = process.env.URL || 'http://127.0.0.1:8100/';
const browser = await chromium.launch({ args: ['--no-sandbox', '--enable-unsafe-swiftshader'] });
const page = await browser.newPage({ viewport: { width: 1400, height: 900 } });

const lines = [];
page.on('console', m => lines.push('[console.' + m.type() + '] ' + m.text().slice(0, 400)));
page.on('pageerror', e => lines.push('[pageerror] ' + (e.stack || e.message).slice(0, 600)));
page.on('requestfailed', r => lines.push('[reqfail] ' + r.url().slice(0, 200) + ' :: ' + (r.failure()?.errorText || '?')));
page.on('response', r => {
  if (r.status() >= 400) lines.push('[http' + r.status() + '] ' + r.url().slice(0, 200));
});

await page.goto(url, { waitUntil: 'domcontentloaded', timeout: 60000 });
await page.waitForTimeout(25000);

const state = await page.evaluate(() => {
  const out = { href: location.href, title: document.title };
  try {
    out.moduleType = typeof Module;
    if (typeof Module === 'object' && Module) {
      out.hasCanvasProp = !!Module.canvas;
      out.calledRun = Module.calledRun;
      out.statusText = (document.getElementById('progress-text') || {}).textContent;
      out.abi = Module.asm ? 'asm' : (Module.wasmMemory ? 'wasmMemory' : 'none');
    }
  } catch (e) { out.err = String(e); }
  out.canvasCount = document.querySelectorAll('canvas').length;
  out.hasSAB = typeof SharedArrayBuffer !== 'undefined';
  out.crossOriginIsolated = self.crossOriginIsolated;
  out.workers = performance.getEntriesByType('resource').filter(r => r.name.includes('worker')).length;
  out.resources = performance.getEntriesByType('resource').map(r => r.name.split('/').pop()).slice(0, 15);
  return out;
});

await page.screenshot({ path: '/tmp/b3dshot/diag.png' });
console.log('=== STATE ===');
console.log(JSON.stringify(state, null, 2));
console.log('=== SIGNALS (' + lines.length + ') ===');
lines.slice(0, 40).forEach(l => console.log(l));
await browser.close();
