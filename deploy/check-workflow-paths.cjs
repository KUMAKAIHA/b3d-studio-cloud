'use strict';
/* Fail when the workflow references repo files without the ours/ prefix.
 *
 * Both checkouts use "path:", so the CI working directory is the workspace root and the
 * repository lives in ours/. A bare 'deploy/...' resolves only from inside the repo, which is
 * never where a run: block executes. That omission cost two full builds:
 *   - the export gate (step 11) failed looking for deploy/check-exports.cjs
 *   - Package failed on 'sed ... deploy/cmake-sync-patch.py'
 * Each was found only after a 60-minute build.
 *
 * Only looks at non-comment lines, and ignores paths that already carry ours/ or belong to the
 * other checkout (slicers/).
 */
const fs = require('fs');
const path = require('path');
const wf = path.join(__dirname, '..', '.github', 'workflows', 'wasm.yml');
const lines = fs.readFileSync(wf, 'utf8').split('\n');

const WATCHED = ['deploy/', 'wasm-bridge/'];
const bad = [];
for (let i = 0; i < lines.length; i++) {
  const raw = lines[i];
  const t = raw.trim();
  if (!t || t.startsWith('#')) continue;
  for (const pfx of WATCHED) {
    const idx = raw.indexOf(pfx);
    if (idx < 0) continue;
    const before = raw.slice(0, idx);
    if (/ours\/$/.test(before)) continue;      // already correct
    if (/[\w$/]$/.test(before)) continue;      // part of a longer path
    if (/echo\s+['"]?$/.test(before)) continue; // inside a message
    bad.push({ line: i + 1, text: t.slice(0, 110) });
    break;
  }
}
if (bad.length) {
  for (const b of bad) console.error('  line ' + b.line + ': ' + b.text);
  console.error('ERROR: ' + bad.length + ' reference(s) to repo files without the ours/ prefix.');
  process.exit(1);
}
console.log('workflow paths: all repo references carry ours/');