import { chromium } from 'playwright';
// Distinguish cold from warm latency. The GUI's first invocation of a command pays for whatever the
// plugin lazily initialises (TLS session, config load, regional endpoint discovery); later calls are
// cheap. If only the FIRST call is slow, the fix is to warm the important ones at startup rather than
// to bound every call. Measured twice in a row here to separate the two.
const BASE = (process.env.B3D_TARGET || 'https://127.0.0.1:8098/');
const USER = process.env.B3D_USER || 'admin', PASS = process.env.B3D_PASS || 'test123456';
const CMDS = ['is_login','query_bind','ping_bind','user_info','user_tasks','slice_info','user_presets'];

const browser = await chromium.launch({ args:['--no-sandbox','--ignore-certificate-errors'] });
const ctx = await browser.newContext({ ignoreHTTPSErrors: true });
const page = await ctx.newPage();
await page.goto(BASE+'login', { waitUntil:'domcontentloaded', timeout:45000 });
await page.fill('input[name="user"]', USER);
await page.fill('input[name="pass"]', PASS);
await Promise.all([page.waitForNavigation({waitUntil:'domcontentloaded',timeout:45000}).catch(()=>{}), page.click('button')]);
await page.goto(BASE, { waitUntil:'domcontentloaded', timeout:90000 });
await page.waitForFunction(() => window.B3DCloud && window.B3DCloud.send, { timeout:60000 });

async function timed(cmd) {
  const t0 = Date.now();
  const v = await page.evaluate((c) => new Promise(res => {
    const t = setTimeout(() => res('__TO__'), 15000);
    Promise.resolve(window.B3DCloud.send({ cmd: c, payload:'', timeout:14000 }))
      .then(x => { clearTimeout(t); res(String(x)); })
      .catch(e => { clearTimeout(t); res('__ERR__'); });
  }), cmd);
  return { ms: Date.now()-t0, to: v === '__TO__' };
}

console.log('command'.padEnd(18) + 'call1'.padStart(8) + 'call2'.padStart(8) + 'call3'.padStart(8) + '   cold/warm ratio');
for (const cmd of CMDS) {
  const a = await timed(cmd);
  const b = await timed(cmd);
  const c = await timed(cmd);
  const ratio = b.ms > 0 ? (a.ms / b.ms).toFixed(1) : 'n/a';
  const flag = a.ms > 1500 && b.ms < 500 ? '  <-- cold only' : '';
  console.log(cmd.padEnd(18) + String(a.ms).padStart(8) + String(b.ms).padStart(8) + String(c.ms).padStart(8) + ('   ' + ratio + 'x').padEnd(20) + flag);
}
await browser.close();