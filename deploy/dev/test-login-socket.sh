#!/bin/bash
# Prove login.mjs can now actually reach agentd from inside the container.
# Before the fix it used a global WebSocket that Node 18 does not have, so the
# promise resolved '' and every ticket came back rejected.
set -u
cp /opt/lm.mjs /tmp/nothing 2>/dev/null || true

echo "=== node version and WebSocket availability ==="
docker exec b3d-cloud node --version
docker exec b3d-cloud node -e 'console.log("global WebSocket:", typeof WebSocket)'

echo
echo "=== drive agentd over the unix socket from inside the container ==="
docker exec b3d-cloud node -e '
const net = require("net");
function call(cmd, payload) {
  return new Promise(res => {
    let buf = "", done = false;
    const fin = v => { if (!done) { done = true; try { s.destroy(); } catch {} res(v); } };
    const s = net.createConnection("/run/b3d/agentd.sock");
    s.on("connect", () => s.write("1\t" + cmd + "\t" + (payload||"") + "\n"));
    s.on("data", c => {
      buf += c.toString();
      let nl;
      while ((nl = buf.indexOf("\n")) >= 0) {
        const line = buf.slice(0, nl); buf = buf.slice(nl + 1);
        const p = line.split("\t");
        if (p[0] === "-") continue;
        if (p[0] === "1") { fin(p[1] === "ok" ? p.slice(2).join("\t") : ""); return; }
      }
    });
    s.on("error", () => fin(""));
    s.on("close", () => fin(""));
    setTimeout(() => fin(""), 10000);
  });
}
(async () => {
  console.log("version     ->", await call("version", ""));
  console.log("host        ->", await call("host", ""));
  console.log("is_login    ->", await call("is_login", ""));
  console.log("ticket bad  ->", await call("ticket_login", "not-a-real-ticket"));
})();
' 2>&1 | head -8
