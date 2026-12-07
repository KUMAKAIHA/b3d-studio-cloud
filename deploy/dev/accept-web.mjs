// Real-browser acceptance for the b3dcloud web BambuStudio.
// Everything here is measured in Chromium; nothing is inferred from source.
import { chromium } from 'playwright';

const TARGET = process.env.B3D_TARGET || 'https://192.168.100.202:8098/';
const USER   = process.env.B3D_USER || 'admin';
const PASS   = process.env.B3D_PASS || 'test123456';
const OUT    = process.env.B3D_OUT || '/opt/b3d/shots';

(async () => {
  const browser = await chromium.launch({
    headless: true,
    args: ['--ignore-certificate-errors', '--use-gl=swiftshader', '--enable-unsafe-swiftshader',
           '--disable-dev-shm-usage', '--no-sandbox'],
  });
  const ctx = await browser.newContext({ ignoreHTTPSErrors: true, viewport: { width: 1600, height: 1000 } });
  const page = await ctx.newPage();

  const failed = [], errors = [], pageErrors = [];
  page.on('requestfailed', r => failed.push(r.url() + ' :: ' + (r.failure()?.errorText || '')));
  page.on('response', r => { if (r.status() >= 400) errors.push(r.status() + ' ' + r.url()); });
  page.on('pageerror', e => pageErrors.push(String(e).slice(0, 300)));

  const result = { target: TARGET, steps: [] };
  const step = (name, value, pass) => { result.steps.push({ name, value, pass }); console.log((pass ? 'PASS ' : 'FAIL ') + name + ' = ' + value); };

  // ---- sign in through the real form (this is the path a user takes) ----
  await page.goto(TARGET + 'login', { waitUntil: 'domcontentloaded', timeout: 60000 });
  const hasUserField = await page.locator('input[name="user"], input#user, input[type="text"]').first().isVisible().catch(() => false);
  if (hasUserField) {
    await page.fill('input[name="user"], input#user, input[type="text"]', USER);
    await page.fill('input[type="password"]', PASS);
    await Promise.all([page.waitForLoadState('domcontentloaded'), page.click('button[type="submit"], input[type="submit"], button')]);
  }
  step('authenticated', page.url(), !page.url().includes('/login'));

  // ---- load the app ----
  await page.goto(TARGET, { waitUntil: 'domcontentloaded', timeout: 120000 });
  // The GUI boots asynchronously inside MEMFS; wait for canvases to stop growing.
  let last = -1, stable = 0;
  for (let i = 0; i < 90; i++) {
    const n = await page.evaluate(() => document.querySelectorAll('canvas').length);
    if (n === last && n > 0) { stable++; if (stable >= 3) break; } else { stable = 0; }
    last = n;
    await page.waitForTimeout(2000);
  }
  const canvases = await page.evaluate(() => document.querySelectorAll('canvas').length);
  // 37 is what a healthy full desktop GUI produces; 2 means the app crashed early.
  step('canvas count', canvases, canvases >= 30);

  // ---- the signed-in identity has to be visible without any console help ----
  const bodyText = await page.evaluate(() => document.body.innerText || '');
  const acct = await page.evaluate(() => {
    const t = document.body.innerText || '';
    const m = t.match(/KUMAKAIHA|682368263/i);
    return m ? m[0] : '';
  });
  step('account visible on page', acct || '(none)', !!acct);

  // The login chip is the permanent sign-in affordance added on top of the overlay.
  const chip = await page.evaluate(() => {
    const els = [...document.querySelectorAll('*')];
    const hit = els.find(e => /登录|sign in|login/i.test(e.textContent || '') && e.children.length === 0
      && e.getBoundingClientRect().width > 0 && getComputedStyle(e).position !== 'static');
    return hit ? hit.textContent.trim().slice(0, 40) : '';
  });
  step('login affordance', chip || '(none)', chip !== '');

  // ---- third-party leakage must be gone ----
  const html = await page.content();
  step('helper-downloads in DOM', (html.match(/helper-downloads/g) || []).length, !/helper-downloads/.test(html));

  // ---- report ----
  step('failed requests', failed.length, failed.length === 0);
  step('http >=400', errors.length, errors.length === 0);
  step('page errors', pageErrors.length, pageErrors.length === 0);

  result.failed = failed.slice(0, 10);
  result.httpErrors = errors.slice(0, 10);
  result.pageErrors = pageErrors.slice(0, 10);

  await page.screenshot({ path: OUT + '/accept-' + Date.now() + '.png', fullPage: false });
  await browser.close();

  result.summary = result.steps.every(s => s.pass) ? 'ALL PASS' : 'FAILED: ' + result.steps.filter(s => !s.pass).map(s => s.name).join(', ');
  console.log('\n=== SUMMARY: ' + result.summary + ' ===');
  console.log(JSON.stringify(result, null, 2));
  process.exit(result.steps.every(s => s.pass) ? 0 : 1);
})().catch(e => { console.error('HARNESS ERROR:', e.message); process.exit(2); });
