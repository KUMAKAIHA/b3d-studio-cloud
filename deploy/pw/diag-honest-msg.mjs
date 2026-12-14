import { chromium } from 'playwright';
// Confirm the form no longer claims success, and that the shell still loads (no regression).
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
page.on('pageerror', e => errs.push(String(e).slice(0,80)));

await page.goto(BASE + 'admin/login', { waitUntil: 'domcontentloaded', timeout: 30000 }).catch(()=>{});
await page.fill('input[name=user]', 'admin').catch(()=>{});
await page.fill('input[name=pass]', 'test123456').catch(()=>{});
await page.click('button[type=submit], input[type=submit]').catch(async () => { await page.evaluate(() => { const f=document.querySelector('form'); if(f) f.submit(); }); });
await page.waitForTimeout(2000);
await page.goto(BASE, { waitUntil: 'domcontentloaded', timeout: 45000 }).catch(()=>{});
await page.waitForTimeout(20000);

console.log('  canvases:', await page.locator('canvas').count());
await page.evaluate(() => window.b3dLogin && window.b3dLogin('CN'));
await page.waitForTimeout(1000);
const hasForm = (await page.locator('#b3d-login-form').count()) > 0;
console.log('  form opened:', hasForm);
if (hasForm) {
  await page.fill('#b3d-lf-acc', 'zzz_honest_probe');
  await page.fill('#b3d-lf-pw', 'zzz_wrong');
  await page.click('#b3d-lf-go');
  await page.waitForTimeout(9000);
  const m = await page.evaluate(() => { const e=document.getElementById('b3d-lf-msg'); return e?e.textContent:''; });
  console.log('  message:', JSON.stringify(m));
  console.log('  claims success?:', /登录成功/.test(m));
  console.log('  stays open (retry possible):', (await page.locator('#b3d-login-form').count()) > 0);
}
console.log('  page errors:', errs.length ? errs.slice(0,2).join(' | ') : 'none');
await browser.close();