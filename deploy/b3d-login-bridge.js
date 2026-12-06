// b3d-login-bridge.js — no wasm rebuild needed.
//
// Two facts make this possible:
//
// 1. BambuStudio's left pane is a wxWebView page that talks to the app with
//    window.postMessage. The wasm build has no handler registered, which is
//    exactly why the console shows "HandleStudio is not defined".
// 2. The cloud plugin cannot run in the tab (x86-64 ELF), but agentd already
//    runs it and is reachable at wss://<host>/cloud with a ticket_login command.
//
// So this file registers the missing handler and turns a Bambu login into a
// ticket_login call on the server. The tab never holds a token; the plugin's
// session lives in its own forked process.
(function () {
  'use strict';

  var CLOUD_URL = (location.protocol === 'https:' ? 'wss://' : 'ws://') + location.host + '/cloud';
  var ws = null, open = false, seq = 1, waiting = {};

  function socket() {
    if (open) return ws;
    if (!ws) {
      try { ws = new WebSocket(CLOUD_URL); } catch (e) { return null; }
      ws.onopen = function () { open = true; log('cloud: connected'); };
      ws.onclose = function () {
        open = false;
        Object.keys(waiting).forEach(function (k) { try { waiting[k](''); } catch (e) {} });
        waiting = {};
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
    }
    return ws;
  }

  function call(cmd, payload, timeout) {
    var s = socket();
    if (!open || !s) return Promise.resolve('');
    var id = String(seq++);
    return new Promise(function (res) {
      waiting[id] = res;
      try { s.send(JSON.stringify({ id: id, cmd: cmd, payload: payload || '' })); }
      catch (e) { delete waiting[id]; res(''); }
      setTimeout(function () { if (waiting[id]) { delete waiting[id]; res(''); } }, timeout || 30000);
    });
  }

  function log() {
    try { console.log.apply(console, ['[b3d]'].concat([].slice.call(arguments))); } catch (e) {}
  }

  // ── the handler BambuStudio expects ───────────────────────────────────────
  // The login page posts {command:"studio_userlogin"|"studio_useroffline"|...}.
  // Asking the server who is signed in answers with the official command JSON.
  window.HandleStudio = function (payload) {
    log('HandleStudio', payload && payload.command);
    if (!payload || !payload.command) return;
    if (payload.command === 'get_login_info' || payload.command === 'user_login') {
      window.postMessage({ command: 'studio_useroffline', sequence_id: '10001' }, '*');
      call('login_cmd', '', 8000).then(function (cmd) {
        if (!cmd) return;
        try {
          var obj = JSON.parse(cmd);
          window.postMessage(obj, '*');
        } catch (e) { log('login_cmd not json', cmd.slice(0, 80)); }
      });
    }
  };

  // The app's own entry point for "here is a ticket from Bambu's web login".
  window.b3dCloudLogin = function (ticket) {
    log('ticket login requested');
    return call('ticket_login', ticket, 45000).then(function (r) {
      log('ticket_login ->', r.slice(0, 120));
      var parts = (r || '').split('\t');
      var signedIn = parts.length > 1 && parts[1] === '1';
      window.postMessage(signedIn
        ? { command: 'studio_userlogin', sequence_id: '10001', data: { name: 'signed in' } }
        : { command: 'studio_useroffline', sequence_id: '10001' }, '*');
      return signedIn;
    });
  };

  window.b3dCloudStatus = function () {
    return call('is_login', '', 8000).then(function (r) { return r === '1'; });
  };

  window.b3dCloudVersion = function () {
    return call('version', '', 8000);
  };

  // Start the socket early so the first click is instant.
  socket();
  log('login bridge ready ->', CLOUD_URL);
})();
