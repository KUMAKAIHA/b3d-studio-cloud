#!/bin/bash
# The objective asks for "multi-account isolation, low memory". Measure both:
# what a session costs, and what N sessions cost, using PSS (shared pages
# counted once) rather than RSS (which double-counts the shared plugin image).
set -u
SOCK=/run/b3d/agentd.sock
SO=/opt/b3d/plugin/libbambu_networking.so

echo "=== container baseline ==="
docker stats --no-stream --format '  {{.Name}} mem={{.MemUsage}} ({{.MemPerc}})' b3d-cloud 2>/dev/null

PID=$(docker exec b3d-cloud pgrep -f b3d-agentd | head -1)
echo "agentd parent pid=$PID"
echo "  parent RSS=$(docker exec b3d-cloud awk '/VmRSS/{print $2" "$3}' /proc/$PID/status 2>/dev/null)"

echo
echo "=== open 4 concurrent sessions ==="
for i in 1 2 3 4; do
  docker exec b3d-cloud node -e "
    const net=require('net'),c=require('crypto');
    const s=net.createConnection(8200,'127.0.0.1');
    let hs=false,b=Buffer.alloc(0);
    const k=c.randomBytes(16).toString('base64');
    s.on('connect',()=>s.write('GET / HTTP/1.1\\r\\nHost: h\\r\\nUpgrade: websocket\\r\\nConnection: Upgrade\\r\\nSec-WebSocket-Key: '+k+'\\r\\nSec-WebSocket-Version: 13\\r\\n\\r\\n'));
    s.on('data',d=>{b=Buffer.concat([b,d]);if(!hs){const i=b.indexOf('\\r\\n\\r\\n');if(i<0)return;hs=true;b=b.subarray(i+4);const p=Buffer.from(JSON.stringify({id:'1',cmd:'version',payload:''}));const m=c.randomBytes(4);const h=Buffer.from([0x81,0x80|p.length]);const x=Buffer.alloc(p.length);for(let j=0;j<p.length;j++)x[j]=p[j]^m[j&3];s.write(Buffer.concat([h,m,x]));return;}});
    setTimeout(()=>{s.destroy();},2500);
  " 2>/dev/null &
done
sleep 1

echo "=== children while 4 sessions are open ==="
docker exec b3d-cloud sh -c 'for p in $(pgrep -f b3d-agentd); do
  rss=$(awk "/VmRSS/{print \$2}" /proc/$p/status 2>/dev/null)
  pss=$(awk "/^Pss:/{print \$2}" /proc/$p/smaps_rollup 2>/dev/null)
  echo "  pid=$p rss=${rss}KB pss=${pss}KB"
done' 2>/dev/null | head -8

wait 2>/dev/null
sleep 2

echo
echo "=== after sessions close ==="
docker stats --no-stream --format '  {{.Name}} mem={{.MemUsage}}' b3d-cloud 2>/dev/null
docker exec b3d-cloud sh -c 'pgrep -fc b3d-agentd' 2>/dev/null | sed 's/^/  agentd processes: /'
