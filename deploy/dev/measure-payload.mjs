async function head(url) {
  try {
    const r = await fetch(url, { method: 'GET', signal: AbortSignal.timeout(30000) });
    const len = r.headers.get('content-length') || '0';
    const buf = await r.arrayBuffer();
    return { status: r.status, bytes: buf.byteLength };
  } catch (e) { return { status: 'err', bytes: 0, msg: String(e).slice(0, 40) }; }
}

(async () => {
  const base = 'https://192.168.100.211:8140';
  const paths = ['/', '/bambustudio.wasm', '/bambustudio.js', '/bambustudio.data',
                 '/b3d-login-bridge.js', '/favicon.ico'];
  let total = 0;
  for (const p of paths) {
    const r = await head(base + p);
    const mb = (r.bytes / 1048576).toFixed(1);
    console.log('  ' + p.padEnd(26) + String(r.status).padEnd(5) + mb + ' MB');
    total += r.bytes;
  }
  console.log('  ' + 'TOTAL'.padEnd(26) + '     ' + (total / 1048576).toFixed(1) + ' MB');
})();