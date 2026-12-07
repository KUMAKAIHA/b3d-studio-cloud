// lan-printer-link.js — the LAN helper is gone, but the symbol must still exist.
//
// History, because this file used to do real work:
//
// The project was originally built on top of a third-party browser port of Bambu
// Studio. That port reached the printer over the local network through a desktop
// helper downloaded from a third-party site, and this file was the page-side half of
// that link - including the "Add printer" box and its helper download links.
//
// This deployment replaces all of that with the OFFICIAL closed plugin
// (libbambu_networking.so) running on the server and talking to Bambu Cloud, exactly
// as the desktop application does. No helper, no third-party downloads, nothing for
// the user to install.
//
// BUT: the C++ side still calls into this symbol. lan_printer_agent.cpp has
//   MAIN_THREAD_EM_ASM({ B3DLan.send(...) })        line 50
//   MAIN_THREAD_EM_ASM({ B3DLan.start() })          line 178
//   MAIN_THREAD_EM_ASM({ B3DLan.sendFile(...) })    line 299
// so an empty file that defines nothing makes the first such call throw
// ReferenceError: B3DLan is not defined, which kills page startup - the GUI collapsed
// to three sidebar entries and an empty body when this was first stubbed out.
//
// So the name stays, as a no-op that reports honestly: LAN printing is not available,
// every call is ignored, and the cloud path is unaffected.
var B3DLan = (function () {
  "use strict";
  var warned = false;
  function note(what) {
    if (warned) return;
    warned = true;
    try { console.info("[b3d] LAN helper disabled (" + what + "); cloud printing is unaffected"); } catch (e) {}
  }
  return {
    // Called when the program wants to talk to a printer on the home network.
    send: function () { note("send"); },
    sendFile: function () { note("sendFile"); },
    // Called at startup on the main thread.
    start: function () { note("start"); },
    // Present so callers that probe it do not have to special-case undefined.
    isConnected: function () { return false; },
    stop: function () {},
  };
})();

// A camera sink is referenced by the same C++ paths. It accepts frames and drops them,
// so a LAN camera request cannot throw; there is no LAN camera in this deployment.
var B3DCam = B3DCam || { feed: function () {}, stop: function () {} };