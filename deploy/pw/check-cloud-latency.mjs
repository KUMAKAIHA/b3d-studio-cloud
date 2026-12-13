import { chromium } from 'playwright';
// Measure per-command latency through the full chain (page -> wss -> agentd -> plugin).
// The desktop GUI calls several of these during startup and in dialogs; any that block for many
// seconds freeze the UI, because the calls are awaited on the wx thread's behalf. Earlier work found
// get_user_presets blocking 85 s and bounded it, so a latency sweep across the inert commands is the
// measurement that finds the rest.
//
// Only commands with no side effects are included: a query that changes state would not be a
// measurement, it would be a mutation performed for science.
const BASE = (process.env.B3D_TARGET || 'https://127.0.0.1:8098/');
const USER = process.env.B3D_USER || 'admin';
const PASS = process.env.B3D_PASS || 'test123456';
const CMDS = [
  'ping','version','is_login','host','server_connected','user_id','user_name','user_nickname',
  'user_avatar','query_bind','ping_bind','studio_info_url','mall_home_url','mall_detail_url',
  'printer_firmware','filament_config','device_region','oss_config','slice_info','subtask_info',
  'my_message','user_tasks','user_presets','queue_projects','filament_spools','print_info',
  'user_info','login_info','soft_match_pending','task_plate_index','sync_slots','queue_config_download',
];
const TIMEOUT = 8000;

const browser = await chromium.launch({ args: ['--no-sandbox','--ignore-certificate-errors'] });
const ctx = await browser.newContext({ ignoreHTTPSErrors: true });
const page = await ctx.newPage();
await page.goto(BASE + 'login', { waitUntil: 'domcontentloaded', timeout: 45000 });
await page.fill('input[name="user"]', USER);
await page.fill('input[name="pass"]', PASS);
await Promise.all([page.waitForNavigation({ waitUntil:'domcontentloaded', timeout:45000 }).catch(()=>{}), page.click('button')]);
await page.goto(BASE, { waitUntil: 'domcontentloaded', timeout: 90000 });
await page.waitForFunction(() => window.B3DCloud && typeof window.B3DCloud.send === 'function', { timeout: 60000 });

const rows = [];
for (const cmd of CMDS) {
  const t0 = Date.now();
  let reply = '';
  try {
    reply = await page.evaluate((c) => new Promise(res => {
      const t = setTimeout(() => res('__TIMEOUT__'), 8000);
      Promise.resolve(window.B3DCloud.send({ cmd: c, payload: '', timeout: 7500 }))
        .then(v => { clearTimeout(t); res(String(v)); })
        .catch(e => { clearTimeout(t); res('__ERR__ ' + String(e).slice(0,40)); });
    }), cmd);
  } catch (e) { reply = '__EVALFAIL__'; }
  const ms = Date.now() - t0;
  const timedOut = reply === '__TIMEOUT__';
  rows.push({ cmd, ms, timedOut, reply: reply.slice(0, 40) });
}

rows.sort((a,b) => b.ms - a.ms);
console.log('command'.padEnd(24) + 'ms'.padStart(7) + '   status');
for (const r of rows) {
  const st = r.timedOut ? 'TIMEOUT' : (r.reply.startsWith('__ERR__') ? 'ERROR' : 'ok');
  console.log(r.cmd.padEnd(24) + String(r.ms).padStart(7) + '   ' + st + (st==='ok' ? '' : '  ' + r.reply));
}
const slow = rows.filter(r => r.ms > 2000 || r.timedOut);
console.log();
console.log('slow or timed out: ' + slow.length + ' / ' + rows.length);
if (slow.length) for (const s of slow) console.log('   >2s: ' + s.cmd + ' = ' + s.ms + 'ms' + (s.timedOut ? ' (TIMEOUT)' : ''));
await browser.close();