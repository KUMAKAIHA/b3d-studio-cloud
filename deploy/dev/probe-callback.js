// Is the ticket callback reachable, and does it really drive agentd?
// Test with a deliberately invalid ticket: the shape of the failure tells us
// whether the request reached agentd or died before it.
const BASE = 'http://127.0.0.1:13618';

async function get(p) {
  const r = await fetch(BASE + p, { signal: AbortSignal.timeout(60000) });
  const t = await r.text();
  return { status: r.status, body: t.slice(0, 200) };
}

(async () => {
  console.log('  /status (before)  ->', JSON.stringify(await get('/status')));
  console.log('  /reset            ->', JSON.stringify(await get('/reset')));
  console.log('  /status (after)   ->', JSON.stringify(await get('/status')));
  console.log('  /callback (no ticket) ->', JSON.stringify(await get('/callback')));
  console.log('  /status           ->', JSON.stringify(await get('/status')));
  console.log('  /callback (bad ticket) ->', JSON.stringify(await get('/callback?ticket=bogus-0000')));
  console.log('  /status (final)   ->', JSON.stringify(await get('/status')));
})();