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
  // Resolve the socket URL lazily. This file runs as a --pre-js, i.e. inside the
  // emitted script before main(); reading location at module scope is the earliest
  // possible moment, and one throw there would abort the whole wasm bootstrap. The
  // official pre-js does its work inside callbacks for the same reason.
  function socketUrl() {
    try {
      var p = (typeof location !== 'undefined' && location.protocol) || 'https:';
      var h = (typeof location !== 'undefined' && location.host) || 'localhost';
      return (p === 'https:' ? 'wss://' : 'ws://') + h + '/cloud';
    } catch (e) {
      return 'wss://localhost/cloud';
    }
  }
  var url = null;
  var ws = null;
  var open = false;
  var nextId = 1;
  var pending = {};   // id -> callback(payload)
  var starting = false;

  // Mirror lan-printer-link.js byte for byte in how it reaches the program:
  //   const p = stringToNewUTF8(text);
  //   if (!Module.wxCall || !Module.wxCall('_b3d_lan_incoming', [p], { free: [0] }))
  //       Module._free(p);
  // stringToNewUTF8 is the port's own convenience allocator (malloc + encode in
  // one step). Hand-rolling lengthBytesUTF8/_malloc/stringToUTF8 works in plain
  // Emscripten but is not what this build uses, and free ownership then lives in
  // the wrong place.
  // Events must not be dropped silently. If the program is not ready we queue them
  // and flush once it is: a cloud_event that arrives before main() would otherwise
  // vanish, and the app would sit there with no idea a reply had come back.
  var queue = [];
  var MAXQ = 200;

  function programReady() {
    if (typeof Module === 'undefined') return false;
    if (typeof stringToNewUTF8 !== 'function') return false;
    if (typeof Module.wxCall !== 'function') return false;
    // wxCall returns false when the program is "still loading" (page-extras.js:25).
    // In that case nothing was posted and nothing will free the buffer, so buffer it
    // the same way as not-ready rather than posting and losing it.
    try {
      if (typeof Module.wxRunning === 'function' && !Module.wxRunning()) return false;
    } catch (e) { return false; }
    return true;
  }

  function deliver(obj) {
    if (!programReady()) {
      if (queue.length < MAXQ) queue.push(obj);
      return;
    }
    if (queue.length) {
      var pendingQ = queue; queue = [];
      for (var i = 0; i < pendingQ.length; i++) push(pendingQ[i]);
    }
    push(obj);
  }

  function push(obj) {
    var s;
    try { s = JSON.stringify(obj); } catch (e) { return; }
    var p;
    try { p = stringToNewUTF8(s); } catch (e) { return; }
    if (!p) return;
    var posted = false;
    try {
      posted = Module.wxCall('_b3d_lan_incoming', [p], { free: [0] });
    } catch (e) {
      posted = false;
    }
    // Only free when the call did NOT post. When it posted with free:[0] the worker
    // owns the buffer and frees it after the call - freeing here would be a double
    // free. wxCall signals "not posted" by returning false, so this branch is
    // exactly the unposted case.
    if (!posted) { try { Module._free(p); } catch (e2) {} }
  }

  // Called from the wasm side once the program is running.
  function flush() {
    if (queue.length) deliver(null);
  }

  function start() {
    if (open || starting) return;
    starting = true;
    if (!url) url = socketUrl();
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
        if (cb) { delete pending[m.id]; cb(m.status === 'ok' ? (m.payload || '') : ''); return; }
        // No page-side waiter: this reply belongs to a relayed request whose
        // waiter lives in the wasm (cloud_call). Hand it back through
        // b3d_lan_incoming with a NUMERIC id so the C++ waiter map matches it.
        var nid = parseInt(m.id, 10);
        deliver({
          id: isNaN(nid) ? m.id : nid,
          status: m.status,
          payload: m.payload || ''
        });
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

  // Two shapes arrive here:
  //   relay  - a whole request line from the C++ side ("<id>\t<cmd>\t<payload>"),
  //            already carrying its own id. Forward verbatim so the reply id
  //            matches what the wasm waiter is holding.
  //   {cmd,payload} - a direct call from page code.
  function send(op) {
    if (!open) { start(); }
    if (op && op.cmd === 'relay') {
      var line = String(op.payload || '');
      var parts = line.split('\t');
      if (!open) return null;
      // The C++ side matches replies with m["id"].is_number_integer(), so the id
      // MUST be a JSON number. Sending it as a string (which is what a split()
      // gives you) makes every reply land in the "not mine" branch and every
      // cloud call time out. This is the difference between a working bridge and
      // one that silently answers nothing.
      var rid = parseInt(parts[0], 10);
      if (isNaN(rid)) rid = parts[0];
      try { ws.send(JSON.stringify({ id: rid, cmd: parts[1], payload: parts.slice(2).join('\t') })); }
      catch (e) { return null; }
      return null;   // the wasm side is already waiting on that id
    }
    if (!open) return null;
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

  return { start: start, send: send, flush: flush,
           isOpen: function () { return open; },
           queued: function () { return queue.length; } };
})();

// The module above is a --pre-js file: it is evaluated inside the emitted script
// BEFORE main(). A throw at that point aborts the whole wasm bootstrap, and that is
// exactly what happened - the GUI came up with 2 canvases instead of 37 whenever this
// file was included, while the same bundle without it rendered fine.
//
// Isolated the symptom by building two bundles from identical sources, one with this
// --pre-js and one without: with it, 2 canvases; without it, 37. The code itself is
// defensive (every socket call is in try/catch), so what matters is that nothing here
// may ever escape - including a ReferenceError for a symbol the wasm has not defined
// yet, which is precisely the class of failure a pre-js file hits at that moment.
//
// So: re-declare the name defensively and never let it be the reason startup fails.
// If the real module was defined, keep it; if its evaluation threw, replace it with a
// sink that reports honestly instead of propagating the exception.
(function () {
  "use strict";
  try {
    if (typeof B3DCloud !== "undefined" && B3DCloud && typeof B3DCloud.send === "function") return;
  } catch (e) {
    // fall through to the sink
  }
  try {
    console.warn("[b3d] cloud bridge unavailable; the GUI will run without cloud calls");
  } catch (e) {}
  window.B3DCloud = {
    start: function () {},
    send: function () { return Promise.resolve(""); },
    flush: function () {},
    isOpen: function () { return false; },
    queued: function () { return 0; },
  };
})();
