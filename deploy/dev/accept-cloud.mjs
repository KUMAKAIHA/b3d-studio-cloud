// End-to-end check for the cloud path: call the exported functions and require real data.
import { chromium } from 'playwright';
const T = process.env.B3D_TARGET || 'https://192.168.100.202:8098/';
const b = await chromium.launch({ headless: true, args: [
  '--ignore-certificate-errors','--use-gl=swiftshader','--enable-unsafe-swiftshader',
  '--no-sandbox','--disable-dev-shm-usage',
  '--enable-features=WebAssemblyJSPI','--js-flags=--experimental-wasm-jspi']});
const ctx = await b.newContext({ ignoreHTTPSErrors: true, viewport:{width:1400,height:900} });
const p = await ctx.newPage();
const steps = [];
const check = (n, v, ok) => { steps.push({n, v, ok}); console.log((ok ? 'PASS ' : 'FAIL ') + n + ' = ' + v); };

await p.goto(T + 'login', { waitUntil: 'domcontentloaded' });
await p.fill('input[name="user"]', 'admin');
await p.fill('input[name="pass"]', 'test123456');
await Promise.all([p.waitForNavigation({waitUntil:'domcontentloaded'}).catch(()=>{}), p.click('button')]);
await p.goto(T, { waitUntil: 'domcontentloaded' });
let last = -1;
for (let i=0;i<40;i++){ const n = await p.evaluate(()=>document.querySelectorAll('canvas').length).catch(()=>0); if (n>=30 && n===last) break; last=n; await p.waitForTimeout(2000); }
await p.waitForTimeout(6000);

const api = await p.evaluate(() => {
  const M = window.Module || {};
  const s = (name) => {
    try {
      const fn = M[name]; if (typeof fn !== 'function') return { err: 'not exported' };
      const ret = fn(0);
      if (typeof ret === 'number' && M.UTF8ToString) { const v = M.UTF8ToString(ret); try { M._free && M._free(ret); } catch(e){} return { str: v }; }
      return { raw: ret };
    } catch (e) { return { err: String(e).slice(0,80) }; }
  };
  const num = (name) => { try { const fn = M[name]; return typeof fn === 'function' ? fn(0) : 'not exported'; } catch(e){ return 'ERR'; } };
  return {
    exported: Object.keys(M).filter(k => /^_b3d_cloud_/.test(k)).length,
    user_id: s('_b3d_cloud_user_id'),
    host: s('_b3d_cloud_host'),
    login: num('_b3d_cloud_login'),
    canvases: document.querySelectorAll('canvas').length,
  };
});
console.log('api:', JSON.stringify(api));

check('cloud exports', api.exported, api.exported >= 12);
check('canvas', api.canvases, api.canvases >= 30);
const uid = api.user_id && (api.user_id.str || api.user_id.raw);
check('user_id returns an account', JSON.stringify(uid), String(uid || '').match(/^[0-9]{6,}$/) !== null);
check('login returns true', JSON.stringify(api.login), api.login === 1 || api.login === true);

const ok = steps.every(s => s.ok);
console.log('\n=== ' + (ok ? 'CLOUD OK' : 'CLOUD NOT WORKING: ' + steps.filter(s=>!s.ok).map(s=>s.n).join(', ')) + ' ===');
await b.close();
process.exit(ok ? 0 : 1);
