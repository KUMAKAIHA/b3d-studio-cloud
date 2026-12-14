import { chromium } from 'playwright';
// Printer/sign-in acceptance, corrected a second time.
//
// History of this check getting it wrong:
//   1. printed `bind` and called -1 an empty list - bind pairs ONE printer from (dev_ip,dev_id)
//   2. asserted 'a session conf must grow past 768 bytes' - wrong: a bogus credential produces a SMALLER
//      blob (368-400 B) because the template carries more structure than a worthless token
//
// The three signals that actually decide it, per docs/change-user-writes-disk.md:
//   1. the session's conf md5 differs from the preseed template
//   2. that session reports user_info other than -1
//   3. query_bind no longer returns 404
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
    return String((await x.json()).reply || '');
  };
  return {
    canvases: document.querySelectorAll('canvas').length,
    is_login: await q('is_login'),
    user_name: await q('user_name'),
    server_connected: await q('server_connected'),
    user_info: await q('user_info'),
    query_bind: await q('query_bind'),
  };
});

const authOk = !/^-1/.test(r.user_info.trim());
const routeOk = !/404/.test(r.query_bind);
console.log('  canvases:', r.canvases);
console.log('  is_login:', JSON.stringify(r.is_login), '(local flag)');
console.log('  user_name:', JSON.stringify(r.user_name));
console.log('  server_connected:', JSON.stringify(r.server_connected));
console.log('  user_info:', JSON.stringify(r.user_info), '<- -1 = no usable credential');
console.log('  query_bind:', JSON.stringify(r.query_bind.slice(0,80)));
console.log('  SIGNAL 1 (user_info not -1):', authOk ? 'PASS' : 'NO');
console.log('  SIGNAL 2 (query_bind not 404):', routeOk ? 'PASS' : 'NO');
console.log('  SIGNED IN:', authOk && routeOk ? 'YES' : 'NO (needs a real credential)');
console.log('  page errors:', errs.length ? errs.slice(0,2).join(' | ') : 'none');
await browser.close();