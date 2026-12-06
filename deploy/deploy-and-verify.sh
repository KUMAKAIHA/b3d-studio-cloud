#!/bin/bash
# Pull the freshly rebuilt image, replace the running container, and prove the
# reaper fix landed in production (no zombies after real sessions).
set -u
NAME=b3d-cloud
PORT=8140
GHCR=ghcr.io/kumakaiha/b3d-studio-cloud:latest

echo "=== pull ==="
T=$(cat /tmp/ghtoken)
echo "$T" | docker login ghcr.io -u KUMAKAIHA --password-stdin >/dev/null 2>&1
docker pull "$GHCR" 2>&1 | tail -3

echo "=== restart with the new image ==="
docker rm -f $NAME >/dev/null 2>&1
docker run -d --name $NAME --restart unless-stopped \
  -p $PORT:8100 -p $((PORT+1)):8101 \
  -v /opt/b3d/www:/opt/b3d/www \
  -v /opt/b3d/container-agents:/var/lib/b3d \
  -e B3D_HOST=192.168.100.211 \
  "$GHCR" >/dev/null

for i in $(seq 1 45); do
  c=$(curl -sk -o /dev/null -w '%{http_code}' "https://127.0.0.1:$PORT/healthz" 2>/dev/null || echo 000)
  [ "$c" = "200" ] && { echo "up after ${i}s"; break; }
  sleep 1
done

echo "=== probes ==="
curl -sk -o /dev/null -w '  healthz   %{http_code}\n' "https://192.168.100.211:$PORT/healthz"
curl -sk -o /dev/null -w '  index     %{http_code}\n' "https://192.168.100.211:$PORT/"
curl -sk -o /dev/null -w '  wasm      %{http_code}\n' "https://192.168.100.211:$PORT/bambustudio.wasm"
curl -sk -o /dev/null -w '  login     %{http_code}\n' "https://192.168.100.211:$PORT/cloud-login/status"

echo "=== zombie check inside the container after 4 sessions ==="
PID=$(docker exec $NAME pgrep -f 'b3d-agentd' | head -1)
echo "  agentd pid=$PID"
for i in 1 2 3 4; do
  docker exec $NAME node -e "
    const net=require('net'),c=require('crypto');
    const s=net.createConnection(8200,'127.0.0.1');
    let hs=false,b=Buffer.alloc(0);
    const k=c.randomBytes(16).toString('base64');
    s.on('connect',()=>s.write('GET / HTTP/1.1\\r\\nHost: h\\r\\nUpgrade: websocket\\r\\nConnection: Upgrade\\r\\nSec-WebSocket-Key: '+k+'\\r\\nSec-WebSocket-Version: 13\\r\\n\\r\\n'));
    s.on('data',d=>{b=Buffer.concat([b,d]);if(!hs){const i=b.indexOf('\\r\\n\\r\\n');if(i<0)return;hs=true;b=b.subarray(i+4);const p=Buffer.from(JSON.stringify({id:'1',cmd:'is_login',payload:''}));const m=c.randomBytes(4);const h=Buffer.from([0x81,0x80|p.length]);const x=Buffer.alloc(p.length);for(let j=0;j<p.length;j++)x[j]=p[j]^m[j&3];s.write(Buffer.concat([h,m,x]));return;}const l=b[1]&0x7f;if(b.length<2+l)return;try{const o=JSON.parse(b.subarray(2,2+l).toString());if(o.type==='reply'){console.log(o.payload);s.destroy();}}catch(e){}});
    setTimeout(()=>{s.destroy();},8000);
  " 2>/dev/null | head -1
done
sleep 2
echo "  zombies: $(docker exec $NAME sh -c "ps --ppid $PID -o stat= 2>/dev/null | grep -c Z" || echo 0)"

echo "=== logs ==="
docker logs $NAME 2>&1 | head -8
