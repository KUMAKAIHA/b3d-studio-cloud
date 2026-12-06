// Real-browser verification against the deployed 211 instance.
// Runs on Windows with the system Chrome (158), which supports the JSPI imports
// (WebAssembly.Suspending) that this build uses.
import { chromium } from 'playwright';

const URL_ = process.env.TARGET || 'http://192.168.100.211:8100/';
const OUT = process.env.OUT || 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';

const browser = await chromium.launch({
  channel: 'chrome',
  args: ['--no-sandbox', '--enable-unsafe-swiftshader', '--use-angle=swiftshader'],
});
console.log('browser', browser.version());

const page = await browser.newPage({ viewport: { width: 1600, height: 1000 } });
const signals = [];
page.on('console', m => { if (m.type() === 'error') signals.push('[err] ' + m.text().slice(0, 250)); });
page.on('pageerror', e => signals.push('[pageerror] ' + (e.stack || e.message).slice(0, 400)));
page.on('requestfailed', r => signals.push('[reqfail] ' + r.url().slice(-60) + ' :: ' + (r.failure()?.errorText || '')));
page.on('response', r => { if (r.status() >= 400) signals.push('[http' + r.status() + '] ' + r.url().slice(-60)); });

console.log('goto', URL_);
await page.goto(URL_, { waitUntil: 'domcontentloaded', timeout: 180000 });

let readyAt = null;
for (let i = 0; i < 120; i++) {
  await page.waitForTimeout(2000);
  const st = await page.evaluate(() => {
    const c = document.querySelectorAll('canvas');
    return {
      canvases: c.length,
      visible: c.length ? getComputedStyle(c[0]).display : 'n/a',
      status: (document.getElementById('progress-text') || {}).textContent || '',
      title: document.title || '',
    };
  }).catch(() => ({}));
  if (i % 5 === 0) console.log('t=' + i * 2 + 's', JSON.stringify(st));
  if (st.canvases > 0 && st.visible !== 'none') { readyAt = i * 2; console.log('CANVAS-VISIBLE at ' + readyAt + 's'); break; }
}

await page.waitForTimeout(15000);
const final = await page.evaluate(() => ({
  canvases: document.querySelectorAll('canvas').length,
  title: document.title,
  w: document.querySelector('canvas') ? document.querySelector('canvas').width : 0,
  h: document.querySelector('canvas') ? document.querySelector('canvas').height : 0,
})).catch(() => ({}));

const shot = OUT + '/slicer-211.png';
await page.screenshot({ path: shot });
console.log('FINAL ' + JSON.stringify(final));
console.log('SCREENSHOT ' + shot);
console.log('SIGNALS(' + signals.length + ')');
signals.slice(0, 10).forEach(s => console.log('  ' + s));
await browser.close();
