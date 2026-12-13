import { chromium } from 'playwright';
// canvases=0 at t+12s but the acceptance sees 37 at t+17s. Is this a timing window or did my
// clicking break it? Measure the canvas count over time WITHOUT interacting, then again WITH.
const BASE = (process.env.B3D_TARGET || 'https://127.0.0.1:8098/');
const USER = process.env.B3D_USER || 'admin', PASS = process.env.B3D_PASS || 'test123456';

async function session(interact) {
  const browser = await chromium.launch({ args: ['--no-sandbox','--ignore-certificate-errors'] });
  const ctx = await browser.newContext({ ignoreHTTPSErrors: true });
  const page = await ctx.newPage();
  await page.goto(BASE + 'login', { waitUntil: 'domcontentloaded', timeout: 45000 });
  await page.fill('input[name="user"]', USER);
  await page.fill('input[name="pass"]', PASS);
  await Promise.all([page.waitForNavigation({ waitUntil: 'domcontentloaded', timeout: 45000 }).catch(()=>{}), page.click('button')]);
  await page.goto(BASE, { waitUntil: 'domcontentloaded', timeout: 90000 });

  const samples = [];
  for (let t = 0; t <= 30; t += 3) {
    const n = await page.evaluate(() => document.querySelectorAll('canvas').length);
    samples.push(t + 's:' + n);
    if (interact && t === 12) { try { await page.mouse.click(300, 30); } catch {} }
    await new Promise(r => setTimeout(r, 3000));
  }
  await browser.close();
  return samples.join('  ');
}

console.log('  WITHOUT interaction: ' + await session(false));
console.log('  WITH one menu click at 12s: ' + await session(true));