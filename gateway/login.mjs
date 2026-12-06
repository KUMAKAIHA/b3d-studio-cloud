// Bambu Cloud login, done the way the desktop app does it.
//
// The official flow (WebUserLoginDialog.cpp + HttpServer.cpp):
//
//   app opens  <host>/sign-in  in a webview
//   Bambu's page asks the app for a local callback:
//        {command:"get_localhost_url"}
//   app answers {response:{base_url:"http://127.0.0.1:13618"}}
//   user signs in; Bambu redirects that webview to
//        http://127.0.0.1:13618/callback?ticket=...&redirect_url=...
//   app exchanges the ticket for tokens and calls change_user()
//
// Here the "app" is the server. The ticket goes straight into agentd, which
// runs the real plugin, so the token never lives in the browser.
import http from 'node:http';

const PORT = Number(process.env.LOGIN_PORT || 13618);
const GATEWAY = process.env.GATEWAY_SOCK || 'http://127.0.0.1:8200';

// One pending login at a time per ticket; the browser polls /status.
const state = {
  phase: 'idle',      // idle | waiting | signed_in | failed
  detail: '',
  at: 0,
};

function json(res, code, body) {
  const s = JSON.stringify(body);
  res.writeHead(code, {
    'content-type': 'application/json; charset=utf-8',
    'content-length': Buffer.byteLength(s),
    'access-control-allow-origin': '*',
    'cache-control': 'no-store',
  });
  res.end(s);
}

// Send one command to agentd and return its payload.
function agentd(cmd, payload) {
  return new Promise(resolve => {
    let done = false;
    let ws;
    const finish = v => { if (!done) { done = true; try { ws && ws.close(); } catch {} resolve(v); } };
    try { ws = new WebSocket(GATEWAY.replace('http', 'ws') + '/'); }
    catch (e) { return resolve(''); }
    const id = String(Date.now());
    ws.onopen = () => ws.send(JSON.stringify({ id, cmd, payload: payload || '' }));
    ws.onmessage = ev => {
      let m; try { m = JSON.parse(ev.data); } catch { return; }
      if (m.type === 'reply' && m.id === id) finish(m.status === 'ok' ? (m.payload || '') : '');
    };
    ws.onerror = () => finish('');
    setTimeout(() => finish(''), 60000);
  });
}

const server = http.createServer(async (req, res) => {
  const url = new URL(req.url, 'http://127.0.0.1');

  // What the login page asks for: where to send the user back to.
  if (url.pathname === '/get_localhost_url' || url.pathname === '/api/get_localhost_url') {
    return json(res, 200, { response: { base_url: 'http://127.0.0.1:' + PORT } });
  }

  // Bambu redirects here with the ticket. This is the whole point.
  if (url.pathname === '/callback' || url.pathname === '/api/sign-in/ticket') {
    const ticket = url.searchParams.get('ticket') || '';
    const back = url.searchParams.get('redirect_url') || '';
    if (!ticket) {
      state.phase = 'failed'; state.detail = 'no ticket in callback'; state.at = Date.now();
      return json(res, 400, { result: 'fail', reason: 'missing ticket' });
    }
    state.phase = 'waiting'; state.detail = 'exchanging ticket'; state.at = Date.now();

    const r = await agentd('ticket_login', ticket);
    // agentd replies "<rc>\t<signed_in>\t<login_info json>"
    const parts = (r || '').split('\t');
    const ok = parts.length > 1 && parts[1] === '1';

    state.phase = ok ? 'signed_in' : 'failed';
    state.detail = ok ? 'signed in' : (parts[0] || 'ticket rejected');
    state.at = Date.now();

    if (back) {
      const sep = back.includes('?') ? '&' : '?';
      res.writeHead(302, { location: back + sep + 'result=' + (ok ? 'success' : 'fail') });
      return res.end();
    }
    return json(res, ok ? 200 : 401, { result: ok ? 'success' : 'fail', detail: state.detail });
  }

  if (url.pathname === '/status') {
    return json(res, 200, { phase: state.phase, detail: state.detail, at: state.at });
  }

  if (url.pathname === '/healthz') {
    res.writeHead(200, { 'content-type': 'text/plain' });
    return res.end('ok\n');
  }

  json(res, 404, { error: 'not found' });
});

server.listen(PORT, '127.0.0.1', () => {
  console.log('[login] callback server on 127.0.0.1:' + PORT);
});
