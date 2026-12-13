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
import net from 'node:net';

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
//
// The image runs Node 18, which has NO global WebSocket (added in 22). Using
// `new WebSocket(...)` here threw, the promise resolved '', and every real
// login silently failed with "ticket rejected" even for a good ticket.
// Talk to agentd over its unix socket instead - one line out, one line back.
// (net is already imported at the top of this file.)
const AGENTD_SOCK = process.env.AGENTD_SOCK || '/run/b3d/agentd.sock';

function agentd(cmd, payload) {
  return new Promise(resolve => {
    let done = false;
    const finish = v => { if (!done) { done = true; try { sock.destroy(); } catch {} resolve(v); } };
    let sock;
    try { sock = net.createConnection(AGENTD_SOCK); }
    catch (e) { return resolve(''); }
    let buf = '';
    sock.on('connect', () => {
      sock.write('1\t' + cmd + '\t' + (payload || '') + '\n');
    });
    sock.on('data', chunk => {
      buf += chunk.toString('utf8');
      let nl;
      while ((nl = buf.indexOf('\n')) >= 0) {
        const line = buf.slice(0, nl); buf = buf.slice(nl + 1);
        const parts = line.split('\t');
        if (parts[0] === '-') continue;            // event line, ignore
        if (parts[0] === '1') {
          const unesc = s => String(s ?? '').replace(/\\n/g, '\n').replace(/\\r/g, '\r').replace(/\\t/g, '\t');
          finish(parts[1] === 'ok' ? unesc(parts.slice(2).join('\t')) : '');
          return;
        }
      }
    });
    sock.on('error', () => finish(''));
    sock.on('close', () => finish(''));
    setTimeout(() => finish(''), 60000);
  });
}

const server = http.createServer(async (req, res) => {
  const url = new URL(req.url, 'http://127.0.0.1');

  // What the login page asks for: where to send the user back to.
  if (url.pathname === '/get_localhost_url' || url.pathname === '/api/get_localhost_url') {
    // base_url is where BAMBU must send the browser back to. It has to be an origin the browser can
    // actually reach, which rules out the loopback this used to return: the browser runs on the user's
    // machine, so http://127.0.0.1:13618 pointed at their own computer (measured: nothing listening
    // there) and the ticket could never arrive - every sign-in ended at 'no ticket in callback'.
    //
    // nginx already proxies /cloud-login/ to this server, so the reachable base is the public origin
    // that nginx serves. B3D_PUBLIC_BASE overrides it; otherwise it is derived from the request's Host,
    // which is the origin the browser used to get here - exactly what must be handed back.
    const proto = (req.headers['x-forwarded-proto'] || 'https').split(',')[0].trim();
    const host = req.headers['x-forwarded-host'] || req.headers.host || '';
    const base = process.env.B3D_PUBLIC_BASE
      || (host ? proto + '://' + host + '/cloud-login' : 'http://127.0.0.1:' + PORT);
    return json(res, 200, { response: { base_url: base } });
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

  // Starting a fresh login must clear a previous outcome, otherwise the page's
  // poller sees last attempt's "failed" on its first tick and gives up instantly.
  if (url.pathname === '/reset') {
    state.phase = 'idle'; state.detail = ''; state.at = Date.now();
    return json(res, 200, { ok: true });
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