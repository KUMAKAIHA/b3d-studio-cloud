const { readFileSync } = require('node:fs');
const { inflateRawSync } = require('node:zlib');
const buf = readFileSync(process.argv[2]);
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
const target = Object.keys(out).find(n => /6_Build/.test(n));
if (!target) { console.log('no build step; entries:', Object.keys(out).join(', ')); process.exit(0); }
const lines = out[target].split(String.fromCharCode(10));
console.log('build log lines: ' + lines.length);
console.log('--- last 45 ---');
lines.slice(-45).forEach(l => console.log(l.slice(0, 170)));