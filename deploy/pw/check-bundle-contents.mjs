// A directory returning 200 proves nothing about its contents: the server can serve an index or an
// empty listing for a path that lost its files. Fetch a real file from each root instead.
import { chromium } from 'playwright';

const BASE = (process.env.B3D_TARGET || 'https://127.0.0.1:8098/').replace(/\/$/, '');
// one representative file per root, from the bunble layout this project ships
const PROBES = [
  ['/bambu/resources/shaders/ES', null],
  ['/wx-fonts', null],
  ['/bambu/resources/images', null],
  ['/bambu/resources/data', null],
  ['/bambu/resources/profiles', null],
  ['/bambu/resources/i18n/zh_CN', null],
  ['/bambu/resources/b3d-bundle', null],
];

const browser = await chromium.launch({ args: ['--no-sandbox','--ignore-certificate-errors'] });
const ctx = await browser.newContext({ ignoreHTTPSErrors: true });
const page = await ctx.newPage();
await page.goto(BASE + '/', { waitUntil: 'domcontentloaded', timeout: 60000 });

// Ask the page itself what the bundle exposes: emscripten's FS listing, if available.
const listing = await page.evaluate(async () => {
  try {
    if (!window.Module || !window.Module.FS) return null;
    const out = {};
    for (const p of ['/bambu/resources/data', '/bambu/resources/profiles', '/wx-fonts']) {
      try { out[p] = window.Module.FS.readdir(p).slice(0, 5); } catch (e) { out[p] = 'ERR ' + e.message; }
    }
    return out;
  } catch (e) { return null; }
});
console.log('FS listing sample:');
if (listing) for (const [k, v] of Object.entries(listing)) console.log('  ' + k + ': ' + JSON.stringify(v));
else console.log('  (Module.FS not exposed to page - cannot introspect the bundle from JS)');

await browser.close();