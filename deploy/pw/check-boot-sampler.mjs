import { chromium } from 'playwright';
// Hypothesis: the app boots fine, but my sampler used Node-side setTimeout while the acceptance uses
// page.waitForTimeout. The latter yields to Playwright's driver, which may be what lets the wasm
// download and the wx tree build. Test both samplers against the same boot.
const BASE = (process.env.B3D_TARGET || 'https://127.0.0.1:8098/');
const USER = process.env.B3D_USER || 'admin', PASS = process.env.B3D_PASS || 'test123456';

async function boot(usePageWait) {
  const browser = await chromium.launch({ args: ['--no-sandbox','--ignore-certificate-errors'] });
  const ctx = await browser.newContext({ ignoreHTTPSErrors: true });
  const page = await ctx.newPage();
  await page.goto(BASE + 'login', { waitUntil: 'domcontentloaded', timeout: 45000 });
  await page.fill('input[name="user"]', USER);
  await page.fill('input[name="pass"]', PASS);
  await Promise.all([page.waitForNavigation({ waitUntil: 'domcontentloaded', timeout: 45000 }).catch(()=>{}), page.click('button')]);
  await page.goto(BASE, { waitUntil: 'domcontentloaded', timeout: 90000 });

  const marks = [];
  for (let i = 0; i < 20; i++) {
    const n = await page.evaluate(() => document.querySelectorAll('canvas').length).catch(() => -1);
    marks.push((i * (usePageWait ? 2 : 3)) + 's:' + n);
    if (n >= 30) break;
    if (usePageWait) await page.waitForTimeout(2000); else await new Promise(r => setTimeout(r, 3000));
  }
  await browser.close();
  return marks.join('  ');
}

console.log('  page.waitForTimeout: ' + await boot(true));
console.log('  node setTimeout:     ' + await boot(false));