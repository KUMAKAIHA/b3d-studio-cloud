#!/bin/bash
# Full recovery drill for THIS project only.
#
# A machine reboot would also restart eleven other production containers on this host -
# printfarm, pf-bambu-slicer, spoolman, nodered and others - so it is not a safe test.
# Instead: stop everything belonging to this project, then bring it back the way a boot
# would, and verify the whole chain.
set -u
K="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"

ssh -i "$K" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
echo "=== before ==="
docker ps --filter name=b3d --format '  {{.Names}} {{.Status}}'
curl -sk -o /dev/null -w "  8140=%{http_code}\n" https://127.0.0.1:8140/healthz

echo
echo "=== stop this project only ==="
docker stop b3d-cloud b3d-bundles >/dev/null 2>&1
echo "  stopped both"
docker ps --filter name=b3d --format '  {{.Names}} {{.Status}}' || echo "  (none running)"

echo
echo "=== bring them back the way a boot would ==="
# the restart policy is the mechanism; docker start mimics its effect
docker start b3d-bundles >/dev/null 2>&1
sleep 2
docker start b3d-cloud >/dev/null 2>&1

for i in $(seq 1 90); do
  c=$(curl -sk -o /dev/null -w '%{http_code}' https://127.0.0.1:8140/healthz 2>/dev/null || echo 000)
  [ "$c" = "200" ] && { echo "  healthy after ${i}s"; break; }
  sleep 1
done

echo
echo "=== full chain check ==="
for p in / /favicon.ico /bambustudio.wasm /cloud-login/status /healthz \
         /bambu/resources/web/homepage3/home.html \
         /bambu/resources/web/homepage/js/jquery-3.6.0.min.js \
         /testmodel/cube20.stl; do
  printf "  %-52s " "$p"; curl -sk -o /dev/null -w "%{http_code}\n" "https://127.0.0.1:8140$p"
done

echo
echo "=== the cloud path still answers ==="
docker exec b3d-cloud node -e '
const net=require("net");
function call(cmd){return new Promise(r=>{let b="",d=0;const f=v=>{if(!d){d=1;try{s.destroy()}catch{}r(v)}};
const s=net.createConnection("/run/b3d/agentd.sock");
s.on("connect",()=>s.write("1\t"+cmd+"\t\n"));
s.on("data",c=>{b+=c.toString();let i;while((i=b.indexOf("\n"))>=0){const l=b.slice(0,i);b=b.slice(i+1);const p=l.split("\t");
if(p[0]==="-")continue;if(p[0]==="1"){f(p[1]==="ok"?p.slice(2).join("\t"):"");return}}});
s.on("error",()=>f(""));s.on("close",()=>f(""));setTimeout(()=>f(""),8000)})}
(async()=>{ console.log("  version ->", JSON.stringify(await call("version"))); })();
' 2>&1 | head -3

echo
echo "=== boot log of the restarted app ==="
docker logs b3d-cloud 2>&1 | head -10
REMOTE
