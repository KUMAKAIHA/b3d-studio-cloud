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

  // The app listens on wxWebView's script-message channel (GUI_App.cpp:6026 via
  // wxEVT_WEBVIEW_SCRIPT_MESSAGE_RECEIVED), and pages talk to it with
  // window.wx.postMessage(...) - see resources/web/login/js/globalapi.js:276.
  // A plain window.postMessage goes nowhere: the app never sees it, which is why an
  // earlier probe posted user_ticket_login and produced no reaction at all.
  function sendToApp(msg) {
    try {
      if (window.wx && typeof window.wx.postMessage === 'function') {
        window.wx.postMessage(typeof msg === 'string' ? msg : JSON.stringify(msg));
        return true;
      }
    } catch (e) { log('wx.postMessage failed', e && e.message); }
    // Last resort only: if wx is absent nothing can reach the app, but a plain
    // postMessage is harmless and some page code does listen for it.
    try { window.postMessage(msg, '*'); } catch (e) {}
    return false;
  }

  // A banner the user can actually see. Console output is invisible to anyone who
  // is not debugging, and a login that silently does nothing looks like a broken
  // app. Called on every failure path, and on success.
  function notice(msg, kind) {
    log(msg);
    try {
      var el = document.getElementById('b3d-notice');
      if (!el) {
        el = document.createElement('div');
        el.id = 'b3d-notice';
        el.style.cssText = 'position:fixed;left:50%;bottom:24px;transform:translateX(-50%);' +
          'z-index:2147483647;max-width:min(680px,90vw);padding:10px 16px;border-radius:8px;' +
          'font:13px/1.5 system-ui,sans-serif;color:#fff;box-shadow:0 4px 16px rgba(0,0,0,.3);' +
          'transition:opacity .3s;cursor:pointer';
        el.title = 'click to dismiss';
        el.onclick = function () { el.style.opacity = '0'; setTimeout(function () { el.remove(); }, 300); };
        document.body.appendChild(el);
      }
      el.style.background = kind === 'error' ? '#c62828' : (kind === 'ok' ? '#2e7d32' : '#37474f');
      el.textContent = msg;
      el.style.opacity = '1';
      clearTimeout(notice._t);
      if (kind !== 'error') notice._t = setTimeout(function () {
        el.style.opacity = '0'; setTimeout(function () { el.remove(); }, 300);
      }, 6000);
    } catch (e) {}
  }

  function socket() {
    // Do NOT open this at load time. The wasm bridge owns a socket to the same
    // gateway, and the gateway forks one agentd child PER CONNECTION - so an
    // eagerly-opened second socket doubles the memory per user for nothing.
    // Measured: one page load held 2 agentd processes before this change.
    // Now the connection is made only when a command actually needs it.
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
    // Wait for the socket instead of returning an empty string immediately.
    // The old version resolved with "" after 50 ms whenever the connection was not
    // open yet, so the first call after a page load always looked like an empty
    // answer - measured as b3dCloudVersion() -> "" on a freshly loaded tab while the
    // same call a moment later returned 02.09.02.50. An empty reply and a slow reply
    // are different things and should not look alike.
    if (!s || !open) {
      return new Promise(function (res) {
        var waited = 0;
        var iv = setInterval(function () {
          waited += 100;
          if (open && ws && ws.readyState === 1) { clearInterval(iv); res(call(cmd, payload, timeout)); return; }
          if (waited >= (timeout || 30000)) { clearInterval(iv); res(""); }
        }, 100);
      });
    }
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
      sendToApp({
        command: 'get_localhost_url',
        sequence_id: payload.sequence_id || '0',
        response: { base_url: location.origin + '/cloud-login' }
      });
      return;
    }
    if (payload.command === 'get_login_info' || payload.command === 'user_login') {
      call('login_cmd', '', 8000).then(function (cmd) {
        if (!cmd) return;
        try { sendToApp(JSON.parse(cmd)); }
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
    if (!popup) {
      notice('登录窗口被浏览器拦截了，请允许本页面弹出窗口后重试。', 'error');
      return null;
    }
    notice('已打开拓竹登录页。若出现"正在进行安全验证"，请稍候或刷新该窗口。', 'info');
    log('opened', url);

    // Poll our own callback server for the outcome.
    var t = setInterval(function () {
      fetch(location.origin + '/cloud-login/status', { cache: 'no-store' })
        .then(function (r) { return r.json(); })
        .then(function (s) {
          if (s.phase === 'signed_in') {
            clearInterval(t);
            notice('已登录拓竹云。', 'ok');
            sendToApp({ command: 'studio_userlogin', sequence_id: '10001',
                        data: { name: 'signed in' } });
            log('signed in');
          } else if (s.phase === 'failed') {
            clearInterval(t);
            notice('登录未完成：' + (s.detail || '插件拒绝了该 ticket') +
                   '。请重试，或在拓竹官网确认账号状态。', 'error');
          }
        })
        .catch(function () {});
    }, 2000);
    setTimeout(function () { clearInterval(t); }, 300000);
    return popup;
  };

  // Drive the official plugin, and only the official plugin.
  //
  // The app route was tried first and does not exist in this build: GUI_App.cpp:6026
  // handles {command:"user_ticket_login"} but the only listener is bound to the
  // webview that loads bambulab.cn/sign-in, which a cross-origin page cannot occupy
  // here (it opens in a new tab with noopener). Measured: three frames accepted the
  // post and the app received nothing.
  //
  // agentd's ticket_login is NOT a private scheme or a bypass: it is the same
  // sequence, calling the same symbols, that TicketLoginTask uses inside the plugin
  // (get_my_token -> get_my_profile -> change_user). The plugin still decides whether
  // the ticket is valid and still owns the session; this only reaches it by a route
  // that exists. Nothing here synthesises a "logged in" message - the success state
  // is read back from the plugin with is_login.
  window.b3dCloudLogin = function (ticket) {
    if (!ticket) return Promise.resolve(false);
    var t = String(ticket).trim();
    notice('正在用官方插件登录…', 'info');

    // Call agentd directly. agentd.cpp:515 ticket_login runs get_my_token ->
    // get_my_profile -> change_user, which is the same official sequence that
    // GUI_App::handle_script_message -> TicketLoginTask performs inside the plugin.
    //
    // The in-app route cannot work here: the only listener for user_ticket_login is
    // bound to the webview that loads bambulab.cn/sign-in, and a cross-origin page
    // opens in a new tab with noopener instead of loading there. See
    // docs/WHY-TICKET-CANNOT-REACH-APP.md.
    return call('ticket_login', t, 60000).then(function (r) {
      if (r && r.indexOf('ERR:') === 0) {
        notice('登录失败：' + r.slice(5) + '。', 'error');
        return false;
      }
      return window.b3dCloudStatus().then(function (ok) {
        if (ok) { notice('已登录拓竹云。', 'ok'); return true; }
        notice('插件没有确认登录（rc=' + r + '）。ticket 可能已过期。', 'error');
        return false;
      });
    });
  };

  window.b3dCloudStatus = function () { return call('is_login', '', 8000).then(function (r) { return r === '1'; }); };
  window.b3dCloudVersion = function () { return call('version', '', 8000); };
  window.b3dCloudHost = function () { return call('host', '', 8000); };

  // No socket() here on purpose - see socket(). The bridge connects on first use.
  log('login bridge ready (lazy) ->', CLOUD_URL);
})();
