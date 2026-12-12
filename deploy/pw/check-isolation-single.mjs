import { chromium } from 'playwright';
// Control: ONE context, exactly as the acceptance test does it. If the bridge appears here and not
// in the two-context run, the difference is concurrency, not the bridge itself.
const BASE = (process.env.B3D_TARGET || 'https://127.0.0.1:8098/');
const browser = await chromium.launch({ args: ['--no-sandbox','--ignore-certificate-errors'] });
const c = await browser.newContext({ ignoreHTTPSErrors: true });
const p = await c.newPage();
await p.goto(BASE, { waitUntil: 'domcontentloaded', timeout: 60000 });
try {
  await p.waitForFunction(() => window.B3DCloud && typeof window.B3DCloud.send === 'function', { timeout: 45000 });
  console.log('  single context: bridge READY');
  const v = await p.evaluate(() => window.B3DCloud.send({ cmd: 'ping', payload: '', timeout: 8000 }));
  console.log('  single context: ping -> ' + String(v).slice(0, 40));
} catch (e) {
  console.log('  single context: bridge NEVER appeared');
  const diag = await p.evaluate(() => ({
    haswx: typeof window.Module !== 'undefined',
    keys: Object.keys(window).filter(k => /b3d|cloud|bridge/i.test(k)).slice(0, 10),
  }));
  console.log('  diag: ' + JSON.stringify(diag));
}
await browser.close();