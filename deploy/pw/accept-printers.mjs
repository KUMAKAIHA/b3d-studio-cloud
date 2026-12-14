import { chromium } from 'playwright';
// Printer acceptance, corrected.
//
// The previous version printed `bind` and called -1 an empty list. agentd.cpp:1324 shows bind pairs ONE
// printer from (dev_ip, dev_id) and returns -1 when called without a payload - so it never was evidence
// about a list. See docs/bind-is-not-a-list.md.
//
// The honest signals are:
//   user_info   -> -1 means the plugin has no credential and refuses before sending
//   query_bind  -> 404 Route Not Found means the listing route does not resolve
// A real sign-in must change user_info to a body and query_bind away from 404.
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

const authed = /^-1/.test(r.user_info.trim());
const routed = /404/.test(r.query_bind);

console.log('  canvases:', r.canvases);
console.log('  is_login:', JSON.stringify(r.is_login), '(local seed flag, not a live session)');
console.log('  user_name:', JSON.stringify(r.user_name));
console.log('  server_connected:', JSON.stringify(r.server_connected));
console.log('  user_info:', JSON.stringify(r.user_info), '<- -1 = no credential, refuses before sending');
console.log('  query_bind:', JSON.stringify(r.query_bind.slice(0,90)));
console.log('  AUTHENTICATED:', authed ? 'NO (plugin has no credential)' : 'YES');
console.log('  LISTING ROUTE:', routed ? 'NO (404)' : 'YES');
console.log('  page errors:', errs.length ? errs.slice(0,2).join(' | ') : 'none');
await browser.close();