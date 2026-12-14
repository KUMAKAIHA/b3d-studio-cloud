import { chromium } from 'playwright';
// Same browser flags as accept-web.mjs. Without them WebAssembly.Suspending is undefined, the wx/emscripten
// event loop cannot start, and the page renders 0 canvases - which I mistook for a regression last round.
// These flags are copied from accept-web.mjs:13-23 on purpose, not reinvented.
const browser = await chromium.launch({
  headless: true,
  args: ['--ignore-certificate-errors','--use-gl=swiftshader','--enable-unsafe-swiftshader',
         '--disable-dev-shm-usage','--no-sandbox','--disable-gpu-sandbox',
         '--enable-features=WebAssemblyJSPI','--js-flags=--experimental-wasm-jspi'],
});
const ctx = await browser.newContext({ ignoreHTTPSErrors: true, viewport: { width: 1600, height: 1000 }, locale: 'zh-CN' });
const page = await ctx.newPage();
const BASE = 'https://127.0.0.1:8098/';
const errs = [];
page.on('pageerror', e => errs.push(String(e).slice(0, 90)));

await page.goto(BASE + 'admin/login', { waitUntil: 'domcontentloaded', timeout: 30000 }).catch(()=>{});
await page.fill('input[name=user]', 'admin').catch(()=>{});
await page.fill('input[name=pass]', 'test123456').catch(()=>{});
await page.click('button[type=submit], input[type=submit]').catch(async () => { await page.evaluate(() => { const f=document.querySelector('form'); if(f) f.submit(); }); });
await page.waitForTimeout(2000);

await page.goto(BASE, { waitUntil: 'domcontentloaded', timeout: 45000 }).catch(()=>{});
await page.waitForTimeout(1000);
console.log('  JSPI available:', await page.evaluate(() => typeof WebAssembly.Suspending === 'function'));

// 1) loading-screen button
const loadBtn = await page.locator('#b3d-signin').count();
console.log('  loading button present:', loadBtn > 0);
if (loadBtn > 0) {
  await page.click('#b3d-signin').catch(()=>{});
  await page.waitForTimeout(800);
  console.log('  -> form from loading button:', (await page.locator('#b3d-login-form').count()) > 0);
  await page.click('#b3d-lf-cancel').catch(()=>{});
}

// 2) wait for the shell, then the corner chip
await page.waitForTimeout(19000);
const canvas = await page.locator('canvas').count();
console.log('  canvases:', canvas);
const chip = await page.locator('#b3d-chip').count();
console.log('  chip present:', chip > 0);
if (chip > 0) {
  console.log('  chip text:', JSON.stringify(await page.locator('#b3d-chip-txt').textContent().catch(()=>'')));
  await page.click('#b3d-chip').catch(()=>{});
  await page.waitForTimeout(900);
  const open = (await page.locator('#b3d-login-form').count()) > 0;
  console.log('  -> form from chip:', open);
  if (open) {
    await page.fill('#b3d-lf-acc', 'zzz_chip_probe');
    await page.fill('#b3d-lf-pw', 'zzz_wrong');
    await page.click('#b3d-lf-go');
    await page.waitForTimeout(9000);
    console.log('  submit message:', JSON.stringify(await page.evaluate(() => { const e=document.getElementById('b3d-lf-msg'); return e?e.textContent:''; })));
    console.log('  form open on failure:', (await page.locator('#b3d-login-form').count()) > 0);
  }
}
console.log('  page errors:', errs.length ? errs.slice(0,2).join(' | ') : 'none');
await browser.close();