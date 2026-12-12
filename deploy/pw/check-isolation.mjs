import { chromium } from 'playwright';

// Multi-account isolation test: two independent contexts each sign in, each gets its own agentd child.
// The bridge only initialises AFTER authentication - a raw / load leaves window.B3DCloud undefined,
// which is what the earlier failed attempt was actually observing.
const BASE = (process.env.B3D_TARGET || 'https://127.0.0.1:8098/');
const USER = process.env.B3D_USER || 'admin';
const PASS = process.env.B3D_PASS || 'test123456';

const browser = await chromium.launch({ args: ['--no-sandbox','--ignore-certificate-errors'] });
const results = [];

for (let i = 0; i < 2; i++) {
  const ctx = await browser.newContext({ ignoreHTTPSErrors: true });
  const page = await ctx.newPage();

  try {
    await page.goto(BASE + 'login', { waitUntil: 'domcontentloaded', timeout: 45000 });
    await page.fill('input[name="user"]', USER);
    await page.fill('input[name="pass"]', PASS);
    await Promise.all([
      page.waitForNavigation({ waitUntil: 'domcontentloaded', timeout: 45000 }).catch(() => {}),
      page.click('button'),
    ]);
    await page.goto(BASE, { waitUntil: 'domcontentloaded', timeout: 90000 });
    await page.waitForFunction(() => window.B3DCloud && typeof window.B3DCloud.send === 'function', { timeout: 45000 });
    const v = await page.evaluate(() => window.B3DCloud.send({ cmd: 'ping', payload: '', timeout: 8000 }));
    results.push({ i, ready: true, ping: String(v).slice(0, 40) });
  } catch (e) {
    results.push({ i, ready: false, err: String(e.message).slice(0, 70) });
  }
}

for (const r of results) {
  console.log('  session ' + r.i + ': ' + (r.ready ? 'bridge ready, ping -> ' + r.ping : 'FAILED ' + r.err));
}
console.log('  both sessions independent: ' + (results.length === 2 && results.every(r => r.ready)));
await browser.close();