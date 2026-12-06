#!/bin/bash
# After the restart drill, the first cloud call returned empty. Check whether that was a
# cold-start effect or a real breakage.
set -u
K="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"

ssh -i "$K" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
echo "=== three attempts, spaced ==="
for attempt in 1 2 3; do
  docker exec b3d-cloud node -e '
  const net=require("net");
  function call(cmd){return new Promise(r=>{let b="",d=0;const f=v=>{if(!d){d=1;try{s.destroy()}catch{}r(v)}};
  const s=net.createConnection("/run/b3d/agentd.sock");
  s.on("connect",()=>s.write("1	"+cmd+"	
"));
  s.on("data",c=>{b+=c.toString();let i;while((i=b.indexOf("
"))>=0){const l=b.slice(0,i);b=b.slice(i+1);const p=l.split("	");
  if(p[0]==="-")continue;if(p[0]==="1"){f(p[1]==="ok"?p.slice(2).join("	"):"");return}}});
  s.on("error",()=>f(""));s.on("close",()=>f(""));setTimeout(()=>f(""),10000)})}
  (async()=>{ console.log("  version ->", JSON.stringify(await call("version")));
               console.log("  host    ->", JSON.stringify(await call("host"))); })();
  ' 2>&1 | head -3
  echo "  --- attempt $attempt done ---"
  sleep 4
done

echo
echo "=== through the gateway (page path) ==="
curl -sk https://127.0.0.1:8140/cloud-login/status
echo
docker exec b3d-cloud sh -c 'tail -4 /opt/b3d/log/agentd.log 2>/dev/null'
REMOTE
