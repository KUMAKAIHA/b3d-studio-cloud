#!/bin/sh
set -u
echo "=== seeded? (preseed dir present and entrypoint exported it) ==="
docker exec b3d-adm sh -c 'ls -la /var/lib/b3d/preseed 2>/dev/null || echo "NO PRESEED"'
echo "=== login_info through the REAL service socket ==="
docker exec b3d-adm node -e '
const net=require("net");
const s=net.createConnection("/run/b3d/agentd.sock");
let buf="",pending=new Map(),id=0;
s.on("data",d=>{buf+=d.toString();const L=buf.split("\n");buf=L.pop();
 for(const ln of L){if(!ln.trim())continue;const p=ln.split("\t");
  if(p[0]==="-"){console.log("  EVENT | "+p.slice(1).join(" | "));continue;}
  const cb=pending.get(p[0]);if(cb){pending.delete(p[0]);cb(ln);}}});
function cmd(c,pl,w){return new Promise(r=>{const my=String(++id);pending.set(my,r);s.write(my+"\t"+c+"\t"+(pl||"")+"\n");setTimeout(()=>{if(pending.has(my)){pending.delete(my);r("TIMEOUT")}},w||25000)})}
(async()=>{
 console.log("is_login  => "+(await cmd("is_login")).split("\t")[2]);
 const li=await cmd("login_info","",15000);
 console.log("login_info=> "+li.slice(0,260));
 console.log("verdict   => "+(li.includes("\"data\":{}")?"EMPTY (UI shows sign-in screen)":"NON-EMPTY (UI shows the account)"));
 setTimeout(()=>{s.destroy();process.exit(0)},500);
})();'
