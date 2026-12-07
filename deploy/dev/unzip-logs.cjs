const { readFileSync, writeFileSync } = require('node:fs');
const { inflateRawSync } = require('node:zlib');
const buf = readFileSync(process.env.LOGZIP);
let off = 0; const out = {};
while (off < buf.length - 4) {
  if (buf.readUInt32LE(off) !== 0x04034b50) { off++; continue; }
  const method = buf.readUInt16LE(off + 8);
  const csize = buf.readUInt32LE(off + 18);
  const nlen = buf.readUInt16LE(off + 26);
  const elen = buf.readUInt16LE(off + 28);
  const name = buf.slice(off + 30, off + 30 + nlen).toString();
  const ds = off + 30 + nlen + elen;
  const data = buf.slice(ds, ds + csize);
  try { out[name] = method === 0 ? data.toString() : inflateRawSync(data).toString(); } catch (e) { out[name] = ''; }
  off = ds + csize;
}
const names = Object.keys(out);
console.log('entries: ' + names.join(', '));
for (const n of names) {
  const txt = out[n];
  if (!txt) continue;
  writeFileSync(require('node:path').join(process.env.LOGOUT, 'log-' + n.replace(/[^a-z0-9.]/gi, '_')), txt);
}
const bad = [];
for (const n of names) {
  const lines = (out[n] || '').split(String.fromCharCode(10));
  for (const l of lines) if (/error|failed|fatal|FAILED|Error/.test(l)) bad.push(n + ': ' + l.trim());
}
console.log('error-ish lines: ' + bad.length);
bad.slice(-16).forEach(l => console.log('  ' + l.slice(0, 170)));