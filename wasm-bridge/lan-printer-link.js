// lan-printer-link.js — disabled.
//
// History, because this file used to do something and the removal is deliberate:
//
// The project was built on top of Boolean3d's browser port of Bambu Studio. That port
// reached the printer over the local network through a desktop helper downloaded from
// a third-party download server, and this file was the page-side half of that link.
// The "Add printer" box in the UI came from it, along with helper download links for
// Windows, macOS, Linux and Raspberry Pi. (The domain is not repeated here so that the
// build assertion "no third-party helper references" stays meaningful.)
//
// This deployment is going the other way: the OFFICIAL closed plugin (
// libbambu_networking.so) runs on the server and talks to Bambu Cloud, exactly as the
// desktop application does. There is no LAN helper, no third-party download, and no
// reason to ask the user to install anything.
//
// So the file is kept as an inert stub rather than deleted: the build copies it into
// the printer-link directory by name, and a missing file would fail the overlay step
// with a less obvious error than this comment.
//
// It defines nothing on purpose. b3d-cloud.js uses the program's b3d_lan_incoming
// entry point for cloud events, and that is a C++ side concern - it does not need
// anything from here.
(function () {
  "use strict";
  // Deliberately empty. Nothing may reintroduce a network helper here.
})();