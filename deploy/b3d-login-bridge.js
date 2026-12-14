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

  // ── loading overlay ────────────────────────────────────────────────────────
  // The wasm shell shows a bare "Downloading data..." while 163 MB arrives, which
  // reads as a broken page rather than as progress. This draws a real loader over
  // the app: a mark, a progress bar fed by the shell's own status text, and finally
  // a fade-out when the canvas comes alive. It is purely cosmetic - if anything here
  // throws, the app still loads underneath.
  (function loader() {
    try {
      var css = document.createElement('style');
      css.textContent = [
        '#b3d-load{position:fixed;inset:0;z-index:2147483000;display:flex;flex-direction:column;',
        'align-items:center;justify-content:center;background:#0f1115;color:#e6e9ef;',
        'font:14px/1.6 system-ui,-apple-system,"Segoe UI",sans-serif;transition:opacity .45s ease}',
        '#b3d-load.gone{opacity:0;pointer-events:none}',
        '#b3d-load .mark{width:56px;height:56px;border-radius:14px;background:linear-gradient(135deg,#31c48d,#4f8cff);',
        'display:flex;align-items:center;justify-content:center;font-weight:700;font-size:22px;',
        'color:#0f1115;margin-bottom:22px;animation:b3dpulse 1.6s ease-in-out infinite}',
        '@keyframes b3dpulse{0%,100%{transform:scale(1);opacity:1}50%{transform:scale(.94);opacity:.82}}',
        '#b3d-load h1{font-size:16px;margin:0 0 6px;font-weight:600}',
        '#b3d-load p{margin:0 0 22px;color:#8b93a7;font-size:12.5px;min-height:18px}',
        '#b3d-load .bar{width:260px;height:3px;border-radius:3px;background:#232936;overflow:hidden}',
        '#b3d-load .bar i{display:block;height:100%;width:0;border-radius:3px;',
        'background:linear-gradient(90deg,#31c48d,#4f8cff);transition:width .5s ease}',
        '#b3d-load .hint{margin-top:18px;color:#5d6577;font-size:11.5px}'
      ].join('');
      document.head.appendChild(css);

      var el = document.createElement('div');
      el.id = 'b3d-load';
      // The sign-in entry lives here because the loading screen is the only surface we
      // own before the wasm takes over. Without a button the only way to sign in was to
      // open the console and call b3dCloudLogin(ticket) by hand - which is not a feature.
      el.innerHTML = '<div class="mark">B</div><h1>BambuStudio</h1>' +
        '<p id="b3d-load-msg">正在加载界面…</p>' +
        '<div class="bar"><i id="b3d-load-bar"></i></div>' +
        '<div style="margin-top:22px"><button id="b3d-signin" style="background:#4f8cff;color:#fff;' +
        'border:0;border-radius:8px;padding:10px 22px;font:inherit;font-weight:600;cursor:pointer">' +
        '登录拓竹账号</button></div>' +
        '<div class="hint">登录后即可使用云端打印机与切片上传</div>';
      (document.body || document.documentElement).appendChild(el);

      var msgEl = el.querySelector('#b3d-load-msg');
      var barEl = el.querySelector('#b3d-load-bar');
      var signBtn = el.querySelector('#b3d-signin');
      if (signBtn) {
        signBtn.onclick = function (ev) {
          ev.stopPropagation();
          // b3dLogin is defined further down in this same file; by the time a user can
          // click, it exists. Guard anyway so a cosmetic failure cannot throw.
          if (typeof window.b3dLogin === 'function') window.b3dLogin('CN');
          else msgEl.textContent = '登录模块尚未就绪，请稍候再试';
        };
      }
      var t0 = Date.now(), done = false, pct = 0;

      // The shell writes its status into the page; mirror it instead of inventing one.
      function readStatus() {
        try {
          var t = (document.body && document.body.innerText) || '';
          var m = t.match(/(下载|Downloading|Running|Preparing|Compiling|\.\.\.)/i);
          if (m) msgEl.textContent = m[1] === 'Downloading' ? '正在下载资源…' : '正在启动引擎…';
        } catch (e) {}
      }

      // Progress is a soft estimate: the bar creeps toward 90% and only completes when
      // a canvas actually exists. Faking a fast finish would be worse than a slow bar.
      var iv = setInterval(function () {
        readStatus();
        var secs = (Date.now() - t0) / 1000;
        var target = secs < 4 ? secs * 6 : secs < 20 ? 24 + (secs - 4) * 4.4 : Math.min(90, 95 - 600 / secs);
        pct = Math.max(pct, Math.min(90, target));
        barEl.style.width = pct + '%';
        var n = document.querySelectorAll('canvas').length;
        if (n >= 2 || secs > 120) {
          done = true; clearInterval(iv);
          barEl.style.width = '100%';
          msgEl.textContent = '就绪';
          setTimeout(function () { el.classList.add('gone'); }, 380);
          setTimeout(function () { try { el.remove(); } catch (e) {} }, 1100);
          // The overlay is where sign-in used to live, and removing it removed the only
          // way in: the button vanished once the app started, so a signed-out user had no
          // entry point at all. Put a small permanent one in the corner instead.
          setTimeout(mountSignInChip, 1200);
        }
      }, 250);
    } catch (e) {
      // A cosmetic failure must never block the app.
    }
  })();

  // A permanent sign-in entry for the corner of the window. It reports the real state:
  // it asks the server who is signed in, shows the account name when there is one, and
  // opens Bambu's own sign-in page when there is not.
  function mountSignInChip() {
    try {
      if (document.getElementById("b3d-chip")) return;
      var css = document.createElement("style");
      css.textContent = [
        "#b3d-chip{position:fixed;right:14px;bottom:14px;z-index:2147482000;display:flex;",
        "align-items:center;gap:8px;padding:8px 14px;border-radius:20px;cursor:pointer;",
        "background:#171a21;border:1px solid #333c4d;color:#e6e9ef;",
        "font:13px/1.4 system-ui,-apple-system,\"Segoe UI\",sans-serif;box-shadow:0 4px 16px #0006}",
        "#b3d-chip:hover{background:#1f2430}",
        "#b3d-chip .dot{width:7px;height:7px;border-radius:50%;background:#8b93a7}",
        "#b3d-chip.on .dot{background:#31c48d}"
      ].join("");
      document.head.appendChild(css);
      var chip = document.createElement("div");
      chip.id = "b3d-chip";
      chip.innerHTML = '<span class="dot"></span><span id="b3d-chip-txt">登录拓竹账号</span>';
      chip.title = "登录后即可使用云端打印机与切片上传";
      chip.onclick = function () {
        if (chip.classList.contains("on")) return;
        if (typeof window.b3dLogin === "function") window.b3dLogin("CN");
        else document.getElementById("b3d-chip-txt").textContent = "登录模块未就绪";
      };
      document.body.appendChild(chip);

      // Ask the server who is signed in, and actually use the answer.
      //
      // This used to send build_login_info and ignore the reply, so the chip said
      // "登录拓竹账号" forever - including for a session that was demonstrably signed in
      // (agentd is_login=1, login_info name=KUMAKAIHA). A signed-in account shown as
      // signed-out is worse than no indicator: it tells the user their sign-in failed.
      //
      // login_info is the command that answers this; it returns
      //   {"command":"studio_userlogin","data":{"name":...,"avatar":...}}
      // for a signed-in session and no usable data otherwise.
      var chipTxt = document.getElementById("b3d-chip-txt");
      var lastState = null;
      function applySignedIn(name) {
        try {
          var c = document.getElementById("b3d-chip");
          if (!c || !chipTxt) return;
          var signedIn = !!name;
          if (lastState === signedIn && signedIn) return;
          lastState = signedIn;
          if (signedIn) {
            chipTxt.textContent = name;
            c.classList.add("on");
            c.title = "已登录：" + name;
          } else {
            chipTxt.textContent = "登录拓竹账号";
            c.classList.remove("on");
            c.title = "登录后即可使用云端打印机与切片上传";
          }
        } catch (e) {}
      }
      function refresh() {
        // Ask whoami UNCONDITIONALLY. An earlier version gated this on /cloud-login/status being
        // 'signed_in', which was wrong twice over: that phase only reflects whether our own callback
        // exchanged a ticket (a seeded or already-signed-in session never does), and a stale 'failed'
        // from an unrelated probe suppresses the chip forever. /whoami asks the plugin, which is the
        // only thing that actually knows.
        fetch(location.origin + "/cloud-login/whoami", { cache: "no-store" })
          .then(function (r) { return r.json(); })
          .then(function (w) {
            if (w && w.signed_in && w.name) applySignedIn(w.name);
            else applySignedIn("");
          })
          .catch(function () {});
        // Fallback: the app itself knows the account even when our callback never saw a
        // ticket (a seeded or previously-signed-in session). Ask it directly.
        try {
          if (Module && Module.wxCall) {
            var p = stringToNewUTF8(JSON.stringify({ command: "build_login_info" }));
            if (!Module.wxCall("_b3d_lan_incoming", [p], { free: [0] })) Module._free && Module._free(p);
          }
        } catch (e) {}
      }
      refresh();
      setInterval(refresh, 20000);
    } catch (e) {
      // cosmetic only
    }
  }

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

  // ── dead image host ──────────────────────────────────────────────────────
  // The app builds absolute URLs for oss-cdn.bambulab.com and that host is gone:
  // NXDOMAIN for the name, and even when forced to a live CDN address the CDN answers
  // 530 ("origin not registered"). Every avatar and printer thumbnail pointed there
  // came up blank while the rest of the UI loaded fine.
  //
  // nginx cannot fix this because the URLs are absolute and go straight to the CDN,
  // and a hosts entry cannot either (measured: 530). So rewrite them in the page: a
  // <img>/<source> that fails is re-pointed at the working host, which serves the same
  // paths. Only the CDN host is touched; nothing else is redirected.
  (function fixImages() {
    try {
      var DEAD = /^https?:\/\/oss-cdn\.bambulab\.com\//i;
      var LIVE = 'https://public-cdn.bambulab.com/';
      function swap(el) {
        var s = el.getAttribute && (el.getAttribute('src') || el.getAttribute('srcset'));
        if (!s || !DEAD.test(s)) return;
        var fixed = s.replace(/^https?:\/\/oss-cdn\.bambulab\.com\//i, LIVE);
        if (el.getAttribute('src')) el.setAttribute('src', fixed);
        if (el.getAttribute('srcset')) el.setAttribute('srcset', fixed);
        log('image host rewritten:', fixed.slice(0, 80));
      }
      function sweep(root) {
        if (!root || !root.querySelectorAll) return;
        var list = root.querySelectorAll('img[src], source[srcset], img[srcset]');
        for (var i = 0; i < list.length; i++) swap(list[i]);
      }
      // New nodes appear as pages render, so watch rather than sweep once.
      sweep(document);
      try {
        new MutationObserver(function (ms) {
          for (var i = 0; i < ms.length; i++) {
            var added = ms[i].addedNodes || [];
            for (var j = 0; j < added.length; j++) {
              if (added[j].nodeType === 1) sweep(added[j]);
            }
          }
        }).observe(document.documentElement || document, { childList: true, subtree: true });
      } catch (e) {}
    } catch (e) {
      // Cosmetic only; never block the app.
    }
  })();

  // ── real login ───────────────────────────────────────────────────────────
  // Opens Bambu's own sign-in page. After the user signs in, Bambu redirects
  // with a ticket; /cloud-login/callback on the server hands it to the plugin.
  // Sign-in that actually works from this deployment.
  //
  // window.open('https://bambulab.cn/sign-in') is kept as a fallback, but on this network every
  // bambulab.cn page returns a Cloudflare challenge that a real browser cannot pass (measured: the
  // title stays 请稍候 and no form ever renders). Handing the user that window means they see a
  // verification screen and conclude the app is broken.
  //
  // The API is not challenged, and it takes account+password directly (no captcha). So the primary
  // path is a small local form posting to /cloud-login/password-login; on success the plugin is
  // already signed in server-side, and build_login_info refreshes the UI to show the account.
  window.b3dLogin = function (country) {
    try {
      fetch(location.origin + '/cloud-login/reset', { cache: 'no-store' }).catch(function () {});
      var old = document.getElementById('b3d-login-form');
      if (old) old.remove();

      var wrap = document.createElement('div');
      wrap.id = 'b3d-login-form';
      wrap.style.cssText = 'position:fixed;inset:0;z-index:2147483600;display:flex;align-items:center;' +
        'justify-content:center;background:#0008;font:14px/1.5 system-ui,-apple-system,"Segoe UI",sans-serif';
      wrap.innerHTML =
        '<div style="background:#171a21;border:1px solid #333c4d;border-radius:12px;padding:22px 24px;' +
        'width:min(380px,92vw);color:#e6e9ef;box-shadow:0 12px 40px #000a">' +
        '<div style="font-size:16px;font-weight:600;margin-bottom:4px">登录拓竹账号</div>' +
        '<div style="color:#8b93a7;font-size:12px;margin-bottom:14px">使用拓竹账号密码，经官方 API 登录</div>' +
        '<input id="b3d-lf-acc" placeholder="账号或邮箱" autocomplete="username" ' +
        'style="width:100%;box-sizing:border-box;margin-bottom:10px;padding:9px 11px;border-radius:8px;' +
        'border:1px solid #3a4354;background:#0f1218;color:#e6e9ef;font:inherit">' +
        '<input id="b3d-lf-pw" type="password" placeholder="密码" autocomplete="current-password" ' +
        'style="width:100%;box-sizing:border-box;margin-bottom:14px;padding:9px 11px;border-radius:8px;' +
        'border:1px solid #3a4354;background:#0f1218;color:#e6e9ef;font:inherit">' +
        '<div style="display:flex;gap:8px;justify-content:flex-end">' +
        '<button id="b3d-lf-cancel" style="background:#2a3140;color:#cfd6e4;border:0;border-radius:8px;' +
        'padding:9px 16px;font:inherit;cursor:pointer">取消</button>' +
        '<button id="b3d-lf-go" style="background:#4f8cff;color:#fff;border:0;border-radius:8px;' +
        'padding:9px 18px;font:inherit;font-weight:600;cursor:pointer">登录</button>' +
        '</div>' +
        '<div id="b3d-lf-msg" style="margin-top:12px;font-size:12px;color:#8b93a7;min-height:16px"></div>' +
        '<div style="margin-top:10px;font-size:11px;color:#5f6878">' +
        '此网络无法通过拓竹网页的人机验证，故改用官方 API 登录。</div>' +
        '</div>';
      document.body.appendChild(wrap);

      var acc = wrap.querySelector('#b3d-lf-acc');
      var pw = wrap.querySelector('#b3d-lf-pw');
      var msg = wrap.querySelector('#b3d-lf-msg');
      var go = wrap.querySelector('#b3d-lf-go');
      var cancel = wrap.querySelector('#b3d-lf-cancel');
      function close() { try { wrap.remove(); } catch (e) {} }
      cancel.onclick = close;
      wrap.onclick = function (ev) { if (ev.target === wrap) close(); };
      acc.focus();

      function submit() {
        var a = (acc.value || '').trim();
        var p = pw.value || '';
        if (!a || !p) { msg.style.color = '#ffb4a2'; msg.textContent = '请填写账号和密码'; return; }
        go.disabled = true; go.style.opacity = '0.6';
        msg.style.color = '#8b93a7'; msg.textContent = '正在登录…';
        // Login on THIS page's agentd connection, not through the gateway: change_user only affects the
        // connection it runs on, and the gateway opens a fresh one per call - so its success was always
        // reported for a throwaway instance while the app stayed signed out.
        (window.b3dPasswordLogin ? window.b3dPasswordLogin(a, p) : Promise.resolve({ ok: false, detail: '登录模块未就绪' }))
          .then(function (j) {
            if (j && j.ok) {
              // Now the success is real: b3dPasswordLogin ran change_user on this page's own agentd
              // connection and read is_login back from the same connection before reporting ok. The
              // earlier version's warning is kept in the history (docs/password-login-wrong-session.md)
              // because it was correct at the time.
              msg.style.color = '#31c48d';
              msg.textContent = '登录成功，正在刷新账号…';
              notice('已登录拓竹云。', 'ok');
              setTimeout(function () { close(); refreshSignInChip(); }, 900);
            } else {
              go.disabled = false; go.style.opacity = '1';
              msg.style.color = '#ffb4a2';
              msg.textContent = (j && j.detail) ? String(j.detail) : '登录失败';
            }
          })
          .catch(function (e) {
            go.disabled = false; go.style.opacity = '1';
            msg.style.color = '#ffb4a2'; msg.textContent = '网络错误：' + String(e && e.message || e);
          });
      }
      go.onclick = submit;
      pw.onkeydown = function (ev) { if (ev.key === 'Enter') submit(); };
      acc.onkeydown = function (ev) { if (ev.key === 'Enter') pw.focus(); };
    } catch (e) {
      notice('无法打开登录窗口：' + String(e && e.message || e), 'error');
    }
  };

  // Ask the app to re-read the account so the chip and sidebar reflect the new session.
  function refreshSignInChip() {
    try {
      if (!Module || !Module.wxCall) return;
      var p = stringToNewUTF8(JSON.stringify({ command: 'build_login_info' }));
      if (!Module.wxCall('_b3d_lan_incoming', [p], { free: [0] })) Module._free && Module._free(p);
    } catch (e) {}
  }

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

  // Password login, performed on THIS page's own agentd connection.
  //
  // Why it must live here rather than in the gateway: each agentd connection is its own forked plugin
  // instance with no shared state (docs/password-login-wrong-session.md). A change_user issued from the
  // gateway's short-lived connection signs in a throwaway instance and dies with it - measured: inside one
  // connection user_name flips to the new account, from another it is still the seeded value.
  //
  // call() rides the socket the app itself uses, so change_user lands in the instance that renders the
  // printer list. The token is obtained from the API first (no captcha, no browser, see
  // docs/api-password-login.md), then handed to the plugin exactly as ticket_login would.
  window.b3dPasswordLogin = function (account, password) {
    var a = String(account || '').trim();
    var p = String(password || '');
    if (!a || !p) return Promise.resolve({ ok: false, detail: 'account and password required' });
    notice('正在登录拓竹云…', 'info');

    return fetch(location.origin + '/cloud-login/token', {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ account: a, password: p }),
    }).then(function (r) { return r.json().catch(function () { return {}; }); })
      .then(function (j) {
        if (!j || !j.ok || !j.token) {
          var d = (j && j.detail) ? String(j.detail) : '登录失败';
          notice('登录失败：' + d, 'error');
          return { ok: false, detail: d };
        }
        // Same payload shape ticket_login builds (agentd.cpp:744-754).
        var payload = JSON.stringify({ data: {
          refresh_token: j.refresh_token || '',
          token: j.token,
          expires_in: String(j.expires_in || '3600'),
          refresh_expires_in: String(j.refresh_expires_in || '0'),
          user: { uid: j.uid || '', name: j.name || a, account: j.account || a, avatar: j.avatar || '' },
        } });
        return call('change_user', payload, 30000).then(function (rc) {
          return window.b3dCloudStatus().then(function (loggedIn) {
            if (loggedIn) { notice('已登录拓竹云。', 'ok'); return { ok: true, detail: 'signed in' }; }
            notice('插件没有确认登录（rc=' + rc + '）。', 'error');
            return { ok: false, detail: 'change_user rc=' + rc };
          });
        });
      })
      .catch(function (e) {
        notice('登录请求失败：' + String(e && e.message || e), 'error');
        return { ok: false, detail: String(e && e.message || e) };
      });
  };

  window.b3dCloudStatus = function () { return call('is_login', '', 8000).then(function (r) { return r === '1'; }); };
  window.b3dCloudVersion = function () { return call('version', '', 8000); };
  window.b3dCloudHost = function () { return call('host', '', 8000); };

  // No socket() here on purpose - see socket(). The bridge connects on first use.
  log('login bridge ready (lazy) ->', CLOUD_URL);
})();