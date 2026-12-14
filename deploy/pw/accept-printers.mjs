import { chromium } from 'playwright';
// Printer-list acceptance that does not depend on pixels or DOM text: ask the same session the app
// renders from, via the read-only probe, and report the numbers a real sign-in must change.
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
await page.waitForTimeout(21000);

const r = await page.evaluate(async () => {
  const q = async (cmd) => {
    const x = await fetch('/cloud-login/probe?cmd=' + cmd, { cache: 'no-store' });
    return (await x.json()).reply;
  };
  return {
    canvases: document.querySelectorAll('canvas').length,
    server_connected: await q('server_connected'),
    is_login: await q('is_login'),
    user_name: await q('user_name'),
    bind: await q('bind'),
    query_bind: await q('query_bind').catch(() => 'ERR'),
  };
});
console.log('  canvases:', r.canvases);
console.log('  server_connected:', JSON.stringify(r.server_connected));
console.log('  is_login:', JSON.stringify(r.is_login));
console.log('  user_name:', JSON.stringify(r.user_name));
console.log('  bind:', JSON.stringify(r.bind));
console.log('  query_bind:', JSON.stringify(String(r.query_bind).slice(0,120)));
console.log('  PRINTERS VISIBLE:', r.bind !== '-1' && r.bind !== 'ERR:' ? 'YES' : 'NO (empty list)');
console.log('  page errors:', errs.length ? errs.slice(0,2).join(' | ') : 'none');
await browser.close();