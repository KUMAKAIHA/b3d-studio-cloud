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

  // Sign in with the account's own password, no browser and no ticket.
  //
  // Why: every bambulab.cn web page is behind a Cloudflare challenge that a real Chromium could not pass
  // from this egress (measured: 30 s on 请稍候, no form), while api.bambulab.cn is not challenged at all.
  // Its login endpoint validates account+password directly -
  //   POST /v1/user-service/user/login {"account","password"}
  //     -> {"code":1,"error":"Incorrect account or password."} with no captcha -
  // and returns the same token material the ticket flow ends up feeding to change_user.
  //
  // So the ticket was only one way to obtain a token. This is another, and the only route that needs
  // nothing from the user's browser.
  if (url.pathname === '/password-login' && req.method === 'POST') {
    let body = '';
    try { for await (const chunk of req) body += chunk; }
    catch (e) { return json(res, 400, { ok: false, detail: 'unreadable body' }); }
    let creds; try { creds = JSON.parse(body || '{}'); } catch { return json(res, 400, { ok: false, detail: 'bad json' }); }
    const account = String(creds.account || '').trim();
    const password = String(creds.password || '');
    if (!account || !password) return json(res, 400, { ok: false, detail: 'account and password required' });

    state.phase = 'waiting'; state.detail = 'password login'; state.at = Date.now();
    let reply = {}, httpCode = 0;
    try {
      const r = await fetch('https://api.bambulab.cn/v1/user-service/user/login', {
        method: 'POST',
        headers: { 'content-type': 'application/json', 'x-bbl-client-type': 'slicer',
                   'x-bbl-client-name': 'BambuStudio', 'x-bbl-client-version': '02.09.02.62',
                   'x-bbl-language': 'zh_CN', 'x-bbl-os-type': 'linux' },
        body: JSON.stringify({ account, password }),
      });
      httpCode = r.status;
      reply = await r.json().catch(() => ({}));
    } catch (e) {
      state.phase = 'failed'; state.detail = 'network: ' + String(e).slice(0, 60); state.at = Date.now();
      return json(res, 502, { ok: false, detail: state.detail });
    }

    const d = (reply && reply.data) || reply || {};
    const tok = reply.accessToken || d.accessToken;
    const rtok = reply.refreshToken || d.refreshToken || '';
    if (!tok) {
      state.phase = 'failed';
      state.detail = (reply.error || reply.message || ('login failed http=' + httpCode));
      state.at = Date.now();
      return json(res, 401, { ok: false, detail: state.detail });
    }

    let profile = {};
    try {
      const p = await fetch('https://api.bambulab.cn/v1/user-service/my/profile', {
        headers: { authorization: 'Bearer ' + tok, 'x-bbl-client-type': 'slicer',
                   'x-bbl-client-version': '02.09.02.62', 'x-bbl-language': 'zh_CN' },
      });
      profile = await p.json().catch(() => ({}));
    } catch (e) { /* cosmetic */ }

    const info = { data: {
      refresh_token: rtok, token: tok,
      expires_in: String(reply.expiresIn || d.expiresIn || 3600),
      refresh_expires_in: String(reply.refreshExpiresIn || d.refreshExpiresIn || 0),
      user: {
        uid: String(profile.uidStr || profile.uid || ''),
        name: String(profile.name || ''),
        account: String(profile.account || account),
        avatar: String(profile.avatar || ''),
      },
    } };

    const cr = await agentd('change_user', JSON.stringify(info));
    const rc = parseInt(String(cr || '').split('\t')[0], 10);
    const loggedIn = String(await agentd('is_login', '')).trim() === '1';
    state.phase = loggedIn ? 'signed_in' : 'failed';
    state.detail = loggedIn ? 'signed in (password)' : ('change_user rc=' + rc);
    state.at = Date.now();
    return json(res, loggedIn ? 200 : 401, { ok: loggedIn, detail: state.detail, rc });
  }

  // Who is signed in, in a shape the page can display.
  //
  // The chip used to say "登录拓竹账号" even for a session agentd reported as signed in (is_login=1,
  // login_info name=KUMAKAIHA), because nothing ever read the answer back. This gives the page one
  // small endpoint to ask, rather than making it parse the plugin's studio_userlogin payload.
  //
  // Asked of the plugin, not of our own state: a seeded session never went through the callback, so
  // our phase would be 'idle' while the plugin is genuinely signed in.
  // Exchange account+password for a token and RETURN it - do not call change_user here.
  //
  // This split matters: change_user only affects the agentd connection it runs on, and this server opens
  // a fresh connection per call (docs/password-login-wrong-session.md). So the page performs the
  // change_user itself over its own socket (window.b3dPasswordLogin), and this endpoint's only job is the
  // part that needs no session: talking to the API.
  if (url.pathname === '/token' && req.method === 'POST') {
    let body = '';
    try { for await (const chunk of req) body += chunk; }
    catch (e) { return json(res, 400, { ok: false, detail: 'unreadable body' }); }
    let creds; try { creds = JSON.parse(body || '{}'); } catch { return json(res, 400, { ok: false, detail: 'bad json' }); }
    const account = String(creds.account || '').trim();
    const password = String(creds.password || '');
    if (!account || !password) return json(res, 400, { ok: false, detail: 'account and password required' });

    let reply = {}, httpCode = 0;
    try {
      const r = await fetch('https://api.bambulab.cn/v1/user-service/user/login', {
        method: 'POST',
        headers: { 'content-type': 'application/json', 'x-bbl-client-type': 'slicer',
                   'x-bbl-client-name': 'BambuStudio', 'x-bbl-client-version': '02.09.02.62',
                   'x-bbl-language': 'zh_CN', 'x-bbl-os-type': 'linux' },
        body: JSON.stringify({ account, password }),
      });
      httpCode = r.status;
      reply = await r.json().catch(() => ({}));
    } catch (e) {
      return json(res, 502, { ok: false, detail: 'network: ' + String(e).slice(0, 60) });
    }

    const d = (reply && reply.data) || reply || {};
    const tok = reply.accessToken || d.accessToken;
    if (!tok) return json(res, 401, { ok: false, detail: (reply.error || reply.message || ('login failed http=' + httpCode)) });

    let profile = {};
    try {
      const p = await fetch('https://api.bambulab.cn/v1/user-service/my/profile', {
        headers: { authorization: 'Bearer ' + tok, 'x-bbl-client-type': 'slicer',
                   'x-bbl-client-version': '02.09.02.62', 'x-bbl-language': 'zh_CN' },
      });
      profile = await p.json().catch(() => ({}));
    } catch (e) { /* cosmetic */ }

    return json(res, 200, {
      ok: true,
      token: tok,
      refresh_token: reply.refreshToken || d.refreshToken || '',
      expires_in: reply.expiresIn || d.expiresIn || 3600,
      refresh_expires_in: reply.refreshExpiresIn || d.refreshExpiresIn || 0,
      uid: String(profile.uidStr || profile.uid || ''),
      name: String(profile.name || ''),
      account: String(profile.account || account),
      avatar: String(profile.avatar || ''),
    });
  }

  // Diagnostic shim: run one agentd command and return its raw reply.
  //
  // Why this exists: the app is 37 WebGL canvases, so innerText is just the account name and a printer
  // list can never be asserted by scraping the page. The list is fed by the plugin's `bind` command; the
  // only way to know whether it would render anything is to ask the plugin. This lets a test assert
  // server_connected / bind / query_bind numerically instead of guessing from pixels.
  //
  // Read-only by construction: a whitelist, not a passthrough, so this cannot become a remote console.
  // change_user and ticket_login are deliberately absent - a GET-able endpoint must never mutate a
  // session.
  if (url.pathname === '/probe') {
    const ALLOWED = new Set(['version', 'is_login', 'user_name', 'user_id', 'server_connected',
                             'bind', 'query_bind', 'user_info', 'login_info', 'host', 'device_region']);
    const cmd = String(url.searchParams.get('cmd') || '').trim();
    if (!ALLOWED.has(cmd)) return json(res, 400, { ok: false, detail: 'command not in probe whitelist: ' + cmd });
    const payload = String(url.searchParams.get('payload') || '');
    const reply = await agentd(cmd, payload);
    return json(res, 200, { ok: !String(reply || '').startsWith('ERR:'), command: cmd, reply: String(reply || '') });
  }

  if (url.pathname === '/whoami') {
    const reply = await agentd('login_info', '');
    let name = '', avatar = '', uid = '';
    try {
      const j = JSON.parse(reply || '{}');
      const d = (j && j.data) || {};
      name = d.name || d.nickname || d.account || '';
      avatar = d.avatar || '';
      uid = d.uid || d.uidStr || d.user_id || '';
    } catch (e) {
      // not json / not signed in: fall through with empty fields
    }
    const loggedIn = String(await agentd('is_login', '') || '').trim() === '1';
    return json(res, 200, { signed_in: loggedIn && !!name, name, avatar, uid });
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