// Check the 21 preload resource roots are actually fetchable from the served bundle.
// The acceptance test only paints the main window; a missing preload entry still boots and paints,
// and the 404 surfaces later inside a dialog. These are the paths the link command declares.
import { chromium } from 'playwright';

const BASE = process.env.B3D_TARGET || 'https://127.0.0.1:8098/';
const ROOTS = [
  '/bambu/resources/shaders/ES', '/wx-fonts', '/bambu/resources/images', '/bambu/resources/fonts',
  '/bambu/resources/info', '/bambu/resources/printers', '/bambu/resources/data', '/bambu/resources/flush',
  '/bambu/resources/filament_mixing', '/bambu/resources/calib', '/bambu/resources/tooltip',
  '/bambu/resources/model', '/bambu/resources/profiles_template', '/bambu/resources/dailytip',
  '/bambu/resources/cert', '/bambu/resources/web', '/bambu/resources/hms', '/bambu/resources/i18n',
  '/bambu/resources/profiles', '/bambu/resources/b3d-bundle',
];

const browser = await chromium.launch({ args: ['--no-sandbox','--ignore-certificate-errors'] });
const ctx = await browser.newContext({ ignoreHTTPSErrors: true });
const page = await ctx.newPage();
await page.goto(BASE, { waitUntil: 'domcontentloaded', timeout: 60000 });

let ok = 0, bad = [];
for (const root of ROOTS) {
  const url = BASE.replace(/\/$/, '') + root + '/';
  let status = 0;
  try {
    const r = await page.request.get(url, { timeout: 15000 });
    status = r.status();
  } catch (e) { status = -1; }
  if (status >= 200 && status < 400) ok++;
  else bad.push(root + ' -> ' + status);
}
console.log('resource roots reachable: ' + ok + '/' + ROOTS.length);
if (bad.length) { for (const b of bad) console.log('  UNREACHABLE ' + b); process.exitCode = 1; }
await browser.close();