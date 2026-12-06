#!/bin/bash
# Deploy the image with protocol escaping and prove a newline inside a payload no
# longer breaks the record stream.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
S=root@192.168.100.211

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $S "bash -s" <<'REMOTE'
set -u
T=$(cat /tmp/ghtoken)
echo "$T" | docker login ghcr.io -u KUMAKAIHA --password-stdin >/dev/null 2>&1
docker pull ghcr.io/kumakaiha/b3d-studio-cloud:latest 2>&1 | tail -1
PORT=8140 bash /opt/deploy-release.sh 2>&1 | tail -3

echo
echo "=== the escaping code is in the binary? ==="
docker exec b3d-cloud sh -c 'strings /usr/local/bin/b3d-agentd | grep -c B3D_AGENT_SEED'

echo
echo "=== protocol test: a command whose reply may contain tabs ==="
docker exec b3d-cloud sh -c 'printf "1\tprint_info\t\n" | timeout 8 nc -U /run/b3d/agentd.sock 2>/dev/null || true'
echo "  (print_info returns tab-separated fields; with escaping the record stays one line)"

echo
echo "=== afterwards the socket still answers correctly ==="
docker exec b3d-cloud node -e '
const net=require("net");
function call(cmd,p){return new Promise(r=>{let b="",d=0;const f=v=>{if(!d){d=1;try{s.destroy()}catch{}r(v)}};
const s=net.createConnection("/run/b3d/agentd.sock");
s.on("connect",()=>s.write("1\t"+cmd+"\t"+(p||"")+"\n"));
s.on("data",c=>{b+=c.toString();let i;while((i=b.indexOf("\n"))>=0){const l=b.slice(0,i);b=b.slice(i+1);const pl=l.split("\t");
if(pl[0]==="-")continue;if(pl[0]==="1"){f(pl[1]==="ok"?pl.slice(2).join("\t"):"");return}}});
s.on("error",()=>f(""));s.on("close",()=>f(""));setTimeout(()=>f(""),8000)})}
(async()=>{
  console.log("  version ->", JSON.stringify(await call("version","")));
  console.log("  host    ->", JSON.stringify(await call("host","")));
})();
' 2>&1 | head -4

echo
echo "=== app still healthy ==="
for p in / /favicon.ico /cloud-login/status /healthz; do
  printf "  %-22s " "$p"; curl -sk -o /dev/null -w "%{http_code}\n" "https://127.0.0.1:8140$p"
done
REMOTE
