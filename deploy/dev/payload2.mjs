process.env.NODE_TLS_REJECT_UNAUTHORIZED = '0';
const base = 'https://192.168.100.211:8140';
const paths = ['bambustudio.wasm', 'bambustudio.js', 'bambustudio.data'];
(async () => {
  let total = 0;
  for (const p of paths) {
    const r = await fetch(base + '/' + p, {
      headers: { 'Accept-Encoding': 'gzip' },
      signal: AbortSignal.timeout(120000),
    });
    const buf = await r.arrayBuffer();
    const enc = r.headers.get('content-encoding') || 'none';
    console.log('  ' + p.padEnd(22) + (buf.byteLength / 1048576).toFixed(1).padStart(6) + ' MB  ' + enc);
    total += buf.byteLength;
  }
  console.log('  ' + 'TOTAL'.padEnd(22) + (total / 1048576).toFixed(1).padStart(6) + ' MB   (was 431.9)');
  const idx = await fetch(base + '/', { signal: AbortSignal.timeout(20000) });
  console.log('  index ' + idx.status);
})();