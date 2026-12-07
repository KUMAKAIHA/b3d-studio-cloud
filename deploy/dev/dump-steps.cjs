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
for (const n of Object.keys(out).sort()) {
  const len = (out[n] || '').length;
  console.log('== ' + n + ' (' + len + ' chars)');
  if (len > 0 && len < 3000) console.log((out[n] || '').slice(0, 1200));
  else if (len >= 3000) { const L = (out[n] || '').split(String.fromCharCode(10)); console.log('   first: ' + (L[0] || '').slice(0,150)); console.log('   last : ' + (L[L.length-2] || L[L.length-1] || '').slice(0,150)); }
}