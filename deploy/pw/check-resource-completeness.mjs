import { chromium } from 'playwright';
// Push harder than blind clicks: enumerate the DOM the app builds and interact with what is there,
// then hold a long idle so every lazy fetch has a chance to fail visibly.
const BASE = (process.env.B3D_TARGET || 'https://127.0.0.1:8098/');
const USER = process.env.B3D_USER || 'admin';
const PASS = process.env.B3D_PASS || 'test123456';

const browser = await chromium.launch({ args: ['--no-sandbox','--ignore-certificate-errors'] });
const ctx = await browser.newContext({ ignoreHTTPSErrors: true });
const page = await ctx.newPage();

const failures = [], httpErr = [];
page.on('requestfailed', r => { const e = r.failure()?.errorText || ''; if (!/ERR_ABORTED/.test(e)) failures.push(r.url() + ' :: ' + e); });
page.on('response', r => { if (r.status() >= 400) httpErr.push(r.status() + ' ' + r.url()); });

await page.goto(BASE + 'login', { waitUntil: 'domcontentloaded', timeout: 45000 });
await page.fill('input[name="user"]', USER);
await page.fill('input[name="pass"]', PASS);
await Promise.all([page.waitForNavigation({ waitUntil: 'domcontentloaded', timeout: 45000 }).catch(()=>{}), page.click('button')]);
await page.goto(BASE, { waitUntil: 'domcontentloaded', timeout: 90000 });
await page.waitForFunction(() => window.B3DCloud && typeof window.B3DCloud.send === 'function', { timeout: 45000 });
await new Promise(r => setTimeout(r, 12000));

// What did the app actually build? Report it rather than guessing coordinates.
const dom = await page.evaluate(() => ({
  canvases: document.querySelectorAll('canvas').length,
  scripts: Array.from(document.scripts).map(s => (s.src || '').split('/').pop()).filter(Boolean).slice(0, 12),
  title: document.title,
  bodyChildren: document.body.children.length,
}));
console.log('  dom: ' + JSON.stringify(dom));

// Sweep the top strip, where a GUI menu bar would be, and then idle a long time.
const box = await page.evaluate(() => ({ w: window.innerWidth, h: window.innerHeight }));
console.log('  viewport: ' + box.w + 'x' + box.h);
const y = 18;
for (let x = 60; x < Math.min(box.w, 700); x += 90) {
  try { await page.mouse.click(x, y); } catch {}
  await new Promise(r => setTimeout(r, 900));
}
// Also click into the canvas centre (file panel / viewport) where dialogs originate.
try { await page.mouse.click(Math.round(box.w/2), Math.round(box.h/2)); } catch {}
await new Promise(r => setTimeout(r, 10000));

// Keyboard shortcuts open dialogs the mouse may not reach.
for (const k of ['Control+p', 'Control+o', 'Control+,']) {
  try { await page.keyboard.press(k); } catch {}
  await new Promise(r => setTimeout(r, 2500));
}
await new Promise(r => setTimeout(r, 12000));

console.log('  real request failures: ' + failures.length);
failures.slice(0, 20).forEach(f => console.log('    ' + f.slice(0, 150)));
console.log('  http >= 400: ' + httpErr.length);
httpErr.slice(0, 20).forEach(h => console.log('    ' + h.slice(0, 150)));
const alive = await page.evaluate(() => ({ canvases: document.querySelectorAll('canvas').length }));
console.log('  canvases after interaction: ' + alive.canvases);
await browser.close();
process.exitCode = (failures.length || httpErr.length) ? 1 : 0;