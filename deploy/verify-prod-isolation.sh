#!/bin/bash
# Two things the objective claims that were only proven on bare metal:
#   1. multi-account isolation works in the CONTAINER
#   2. the container comes back by itself after a restart
set -u
NAME=b3d-cloud
PORT=8140

echo "=== 1. restart resilience ==="
BEFORE=$(docker inspect $NAME --format '{{.State.StartedAt}}')
echo "  started at: $BEFORE"
docker restart $NAME >/dev/null
for i in $(seq 1 60); do
  c=$(curl -sk -o /dev/null -w '%{http_code}' "https://127.0.0.1:$PORT/healthz" 2>/dev/null || echo 000)
  [ "$c" = "200" ] && { echo "  healthy again after ${i}s"; break; }
  sleep 1
done
AFTER=$(docker inspect $NAME --format '{{.State.StartedAt}}')
echo "  now started at: $AFTER"
[ "$BEFORE" != "$AFTER" ] && echo "  RESTART-OK" || echo "  restart did not take"

echo
echo "=== 2. isolation inside the container ==="
echo "  agentd processes idle: $(docker exec $NAME sh -c 'pgrep -c b3d-agentd' 2>/dev/null)"

# three concurrent sessions
for i in 1 2 3; do
  docker exec $NAME node -e "
    const net=require('net'),c=require('crypto');
    const s=net.createConnection(8200,'127.0.0.1');
    let hs=false,b=Buffer.alloc(0);
    const k=c.randomBytes(16).toString('base64');
    s.on('connect',()=>s.write('GET / HTTP/1.1\\r\\nHost: h\\r\\nUpgrade: websocket\\r\\nConnection: Upgrade\\r\\nSec-WebSocket-Key: '+k+'\\r\\nSec-WebSocket-Version: 13\\r\\n\\r\\n'));
    s.on('data',d=>{b=Buffer.concat([b,d]);if(!hs){const i=b.indexOf('\\r\\n\\r\\n');if(i<0)return;hs=true;b=b.subarray(i+4);
      const p=Buffer.from(JSON.stringify({id:'1',cmd:'version',payload:''}));
      const m=c.randomBytes(4);const h=Buffer.from([0x81,0x80|p.length]);
      const x=Buffer.alloc(p.length);for(let j=0;j<p.length;j++)x[j]=p[j]^m[j&3];
      s.write(Buffer.concat([h,m,x]));return;}});
    setTimeout(()=>{s.destroy();},3000);
  " 2>/dev/null &
done
sleep 1

echo "  during:"
docker exec $NAME sh -c 'for p in $(pgrep -f b3d-agentd); do
  echo "    pid=$p dir=$(readlink /proc/$p/cwd 2>/dev/null || echo -)"
done' 2>/dev/null | head -6

echo "  session config dirs:"
docker exec $NAME sh -c 'ls -d /var/lib/b3d/agents/s* 2>/dev/null | tail -4' 2>/dev/null

wait 2>/dev/null
sleep 3
echo "  after close: $(docker exec $NAME sh -c 'pgrep -c b3d-agentd' 2>/dev/null) processes"

echo
echo "=== 3. TLS material persisted across restart ==="
docker exec $NAME sh -c 'ls -la /etc/nginx/b3d-tls/ 2>/dev/null | tail -3'
