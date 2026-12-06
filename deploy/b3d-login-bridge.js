// b3d-login-bridge.js — Bambu Cloud login, no wasm rebuild needed.
//
// The wasm build has no handler for the commands the app posts, which is why the
// console says "HandleStudio is not defined". This file registers it and adds a
// real login path that mirrors the desktop flow:
//
//   open <host>/sign-in in a popup
//   Bambu asks the login bridge for a callback (get_localhost_url)
//   Bambu redirects back with ?ticket=..., we hand it to agentd
//   agentd's plugin exchanges it for tokens; the tab never stores a token
//
// The cloud socket is wss://<host>/cloud -> gateway:8200 -> agentd -> the real
// closed-source plugin in its own forked process.
(function () {
  'use strict';

  var CLOUD_URL = (location.protocol === 'https:' ? 'wss://' : 'ws://') + location.host + '/cloud';
  var ws = null, open = false, seq = 1, waiting = {};

  function log() {
    try { console.log.apply(console, ['[b3d]'].concat([].slice.call(arguments))); } catch (e) {}
  }

  function socket() {
    if (ws && (open || ws.readyState === 0)) return ws;
    try { ws = new WebSocket(CLOUD_URL); } catch (e) { return null; }
    ws.onopen = function () { open = true; log('cloud connected'); };
    ws.onclose = function () {
      open = false;
      Object.keys(waiting).forEach(function (k) { try { waiting[k](''); } catch (e) {} });
      waiting = {};
      setTimeout(socket, 2000);
    };
    ws.onmessage = function (ev) {
      var m; try { m = JSON.parse(ev.data); } catch (e) { return; }
      if (m.type === 'reply' && waiting[m.id]) {
        var cb = waiting[m.id]; delete waiting[m.id];
        cb(m.status === 'ok' ? (m.payload || '') : '');
      } else if (m.type === 'event') {
        window.postMessage({ b3dCloudEvent: { name: m.name, payload: m.payload } }, '*');
      }
    };
    return ws;
  }

  function call(cmd, payload, timeout) {
    var s = socket();
    if (!s || !open) return new Promise(function (r) { setTimeout(function () { r(''); }, 50); });
    var id = String(seq++);
    return new Promise(function (res) {
      waiting[id] = res;
      try { s.send(JSON.stringify({ id: id, cmd: cmd, payload: payload || '' })); }
      catch (e) { delete waiting[id]; res(''); }
      setTimeout(function () { if (waiting[id]) { delete waiting[id]; res(''); } }, timeout || 30000);
    });
  }

  // ── the handler the app calls ────────────────────────────────────────────
  window.HandleStudio = function (payload) {
    log('HandleStudio', payload && payload.command);
    if (!payload || !payload.command) return;
    if (payload.command === 'get_localhost_url') {
      // Answer with our own callback origin; the login page uses it verbatim.
      window.postMessage({
        command: 'get_localhost_url',
        sequence_id: payload.sequence_id || '0',
        response: { base_url: location.origin + '/cloud-login' }
      }, '*');
      return;
    }
    if (payload.command === 'get_login_info' || payload.command === 'user_login') {
      call('login_cmd', '', 8000).then(function (cmd) {
        if (!cmd) return;
        try { window.postMessage(JSON.parse(cmd), '*'); }
        catch (e) { log('login_cmd not json'); }
      });
    }
  };

  // ── real login ───────────────────────────────────────────────────────────
  // Opens Bambu's own sign-in page. After the user signs in, Bambu redirects
  // with a ticket; /cloud-login/callback on the server hands it to the plugin.
  window.b3dLogin = function (country) {
    var host = country === 'US' ? 'https://bambulab.com' : 'https://bambulab.cn';
    var w = 640, h = 820;
    var left = (screen.width - w) / 2, top = (screen.height - h) / 2;
    var url = host + '/sign-in';

    // Clear any previous outcome first. Without this the poller reads the last
    // attempt's phase on its first tick: a stale "failed" makes login abort
    // instantly, and a stale "signed_in" reports success before anything happened.
    try { fetch(location.origin + '/cloud-login/reset', { cache: 'no-store' }); } catch (e) {}

    var popup = window.open(url, 'b3d-signin',
      'width=' + w + ',height=' + h + ',left=' + left + ',top=' + top);
    if (!popup) { log('popup blocked'); return null; }
    log('opened', url);

    // Poll our own callback server for the outcome.
    var t = setInterval(function () {
      fetch(location.origin + '/cloud-login/status', { cache: 'no-store' })
        .then(function (r) { return r.json(); })
        .then(function (s) {
          if (s.phase === 'signed_in') {
            clearInterval(t);
            window.postMessage({ command: 'studio_userlogin', sequence_id: '10001',
                                 data: { name: 'signed in' } }, '*');
            log('signed in');
          } else if (s.phase === 'failed') {
            clearInterval(t);
            log('login failed:', s.detail);
          }
        })
        .catch(function () {});
    }, 2000);
    setTimeout(function () { clearInterval(t); }, 300000);
    return popup;
  };

  // Manual path: paste a ticket if the user already has one.
  window.b3dCloudLogin = function (ticket) {
    return call('ticket_login', ticket, 45000).then(function (r) {
      var p = (r || '').split('\t');
      var ok = p.length > 1 && p[1] === '1';
      window.postMessage(ok
        ? { command: 'studio_userlogin', sequence_id: '10001', data: { name: 'signed in' } }
        : { command: 'studio_useroffline', sequence_id: '10001' }, '*');
      return ok;
    });
  };

  window.b3dCloudStatus = function () { return call('is_login', '', 8000).then(function (r) { return r === '1'; }); };
  window.b3dCloudVersion = function () { return call('version', '', 8000); };
  window.b3dCloudHost = function () { return call('host', '', 8000); };

  socket();
  log('login bridge ready ->', CLOUD_URL);
})();
