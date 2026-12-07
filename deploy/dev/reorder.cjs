// Move the strip step to just before Build: net-worker.js is a --pre-js baked into
// bambustudio.js, so editing it after compilation cannot affect the bundle.
const { readFileSync, writeFileSync } = require('node:fs');
const p = process.argv[2];
const lines = readFileSync(p, 'utf8').split('\n');
const idx = (name) => lines.findIndex(l => l.trim() === '- name: ' + name);
let start = idx('Remove the third-party printer helper');
const build = idx('Build');
if (start < 0 || build < 0) { console.log('FAIL: steps not found'); process.exit(1); }
if (start < build) { console.log('  already before Build'); process.exit(0); }
while (start > 0 && lines[start - 1].trim().startsWith('#')) start--;
let end = start;
while (end < lines.length && !(end > start && lines[end].trim().startsWith('- name:'))) end++;
const block = lines.slice(start, end);
const rest = lines.slice(0, start).concat(lines.slice(end));
const b2 = rest.findIndex(l => l.trim() === '- name: Build');
if (b2 < 0) { console.log('FAIL: Build vanished'); process.exit(1); }
const out = rest.slice(0, b2).concat(block).concat(rest.slice(b2));
writeFileSync(p, out.join('\n'));
console.log('  moved ' + block.length + ' lines to before Build');