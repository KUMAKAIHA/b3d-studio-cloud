// B3DCloud — the page's link to the server-side official plugin.
//
// The wasm build cannot dlopen an x86-64 .so, so the real libbambu_networking.so
// runs in agentd behind a websocket gateway. This file is the thin page-side
// half: it turns the wasm's cloud_call() into request/reply over that socket and
// feeds unsolicited events back through b3d_lan_incoming as "cloud_event".
//
// Nothing here holds credentials. The ticket login happens server-side; the tab
// only carries the command.
var B3DCloud = (function () {
  var url = (location.protocol === 'https:' ? 'wss://' : 'ws://') + location.host + '/cloud';
  var ws = null;
  var open = false;
  var nextId = 1;
  var pending = {};   // id -> callback(payload)
  var starting = false;

  // Call into wasm the way lan-printer-link.js does: Module.wxCall, not a bare
  // Module._fn. The emitted module exposes the symbol but the wx port routes
  // calls through wxCall with explicit ownership, and a direct Module._x() call
  // is not the contract the rest of this build uses.
  function deliver(obj) {
    if (typeof Module === 'undefined') return;
    var s = JSON.stringify(obj);
    var n = lengthBytesUTF8(s) + 1;
    var p = _malloc(n);
    if (!p) return;
    stringToUTF8(s, p, n);
    if (!Module.wxCall || !Module.wxCall('_b3d_lan_incoming', [p], { free: [0] })) {
      try { _free(p); } catch (e) {}
    }
  }

  function start() {
    if (open || starting) return;
    starting = true;
    try { ws = new WebSocket(url); } catch (e) { starting = false; return; }
    ws.onopen = function () { open = true; starting = false; };
    ws.onclose = function () {
      open = false; starting = false;
      for (var k in pending) { try { pending[k](''); } catch (e) {} }
      pending = {};
      setTimeout(start, 2000);   // keep trying; the slicer outlives a blip
    };
    ws.onerror = function () { open = false; };
    ws.onmessage = function (ev) {
      var m;
      try { m = JSON.parse(ev.data); } catch (e) { return; }
      if (m.type === 'reply') {
        var cb = pending[m.id];
        if (cb) { delete pending[m.id]; cb(m.status === 'ok' ? (m.payload || '') : ''); }
        return;
      }
      if (m.type === 'event') {
        deliver({ ev: 'cloud_event', name: m.name, payload: m.payload || '' });
        return;
      }
      if (m.type === 'gateway' && m.event === 'connected') {
        deliver({ ev: 'cloud_event', name: 'gateway_connected', payload: m.session || '' });
      }
    };
  }

  function send(op) {
    if (!open) { start(); return null; }
    var id = String(nextId++);
    return new Promise(function (res) {
      pending[id] = res;
      try { ws.send(JSON.stringify({ id: id, cmd: op.cmd, payload: op.payload || '' })); }
      catch (e) { delete pending[id]; res(''); }
      setTimeout(function () {
        if (pending[id]) { delete pending[id]; res(''); }
      }, op.timeout || 20000);
    });
  }

  return { start: start, send: send, isOpen: function () { return open; } };
})();
