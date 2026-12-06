// b3d gateway: the browser's only door to the cloud plugin.
//
//   browser --ws--> gateway --unix--> agentd(child per session) --> api.bambulab.cn
//
// Each WebSocket connection gets its own agentd connection, so its own forked
// child, so its own Bambu agent. No account table, no shared state: the identity
// is whatever that child signs into.
//
// Zero dependencies on purpose - Node's http + a hand-rolled WS frame codec -
// so the image stays small and nothing needs auditing.
import http from 'node:http';
import net from 'node:net';
import crypto from 'node:crypto';

const PORT = Number(process.env.PORT || 8200);
const SOCK = process.env.AGENTD_SOCK || '/run/b3d/agentd.sock';
const MAX_PAYLOAD = 8 * 1024 * 1024;

// ── minimal RFC6455 server frames ───────────────────────────────────────────
function encodeFrame(payload, opcode = 1) {
  const len = payload.length;
  let head;
  if (len < 126) head = Buffer.from([0x80 | opcode, len]);
  else if (len < 65536) { head = Buffer.alloc(4); head[0] = 0x80 | opcode; head[1] = 126; head.writeUInt16BE(len, 2); }
  else { head = Buffer.alloc(10); head[0] = 0x80 | opcode; head[1] = 127; head.writeBigUInt64BE(BigInt(len), 2); }
  return Buffer.concat([head, payload]);
}

function decodeFrames(buf) {
  const out = [];
  let off = 0;
  while (off + 2 <= buf.length) {
    const b0 = buf[off], b1 = buf[off + 1];
    const opcode = b0 & 0x0f;
    const masked = (b1 & 0x80) !== 0;
    let len = b1 & 0x7f;
    let p = off + 2;
    if (len === 126) { if (p + 2 > buf.length) break; len = buf.readUInt16BE(p); p += 2; }
    else if (len === 127) { if (p + 8 > buf.length) break; len = Number(buf.readBigUInt64BE(p)); p += 8; }
    if (len > MAX_PAYLOAD) return { frames: out, close: true };
    const maskLen = masked ? 4 : 0;
    if (p + maskLen + len > buf.length) break;
    let data = buf.subarray(p + maskLen, p + maskLen + len);
    if (masked) {
      const mask = buf.subarray(p, p + 4);
      const un = Buffer.allocUnsafe(len);
      for (let i = 0; i < len; i++) un[i] = data[i] ^ mask[i & 3];
      data = un;
    }
    off = p + maskLen + len;
    out.push({ opcode, data });
    if (opcode === 8) return { frames: out, close: true };
  }
  return { frames: out, consumed: off };
}

const server = http.createServer((req, res) => {
  if (req.url === '/healthz') { res.writeHead(200, { 'content-type': 'text/plain' }); res.end('ok\n'); return; }
  res.writeHead(426, { 'content-type': 'text/plain' }); res.end('websocket only\n');
});

server.on('upgrade', (req, socket) => {
  const key = req.headers['sec-websocket-key'];
  if (!key) { socket.destroy(); return; }
  const accept = crypto.createHash('sha1')
    .update(key + '258EAFA5-E914-47DA-95CA-C5AB0DC85B11').digest('base64');
  socket.write(
    'HTTP/1.1 101 Switching Protocols\r\n' +
    'Upgrade: websocket\r\n' +
    'Connection: Upgrade\r\n' +
    'Sec-WebSocket-Accept: ' + accept + '\r\n\r\n');

  const id = crypto.randomUUID();
  const agent = net.createConnection(SOCK);
  let agentBuf = '';
  let wsBuf = Buffer.alloc(0);
  let closed = false;

  const toWs = obj => { if (!closed) try { socket.write(encodeFrame(Buffer.from(JSON.stringify(obj)))); } catch {} };
  const toAgent = line => { if (!agent.destroyed) agent.write(line + '\n'); };

  agent.on('connect', () => toWs({ type: 'gateway', event: 'connected', session: id }));
  agent.on('data', chunk => {
    agentBuf += chunk.toString('utf8');
    let nl;
    while ((nl = agentBuf.indexOf('\n')) >= 0) {
      const line = agentBuf.slice(0, nl); agentBuf = agentBuf.slice(nl + 1);
      if (!line) continue;
      const parts = line.split('\t');
      // agentd escapes \n, \r and \t inside fields so one record stays on one
      // line; undo that here so the browser receives the plugin's real payload.
      const unesc = s => String(s ?? '').replace(/\\n/g, '\n').replace(/\\r/g, '\r').replace(/\\t/g, '\t');
      if (parts[0] === '-') toWs({ type: 'event', name: unesc(parts[1]), payload: unesc(parts[2]) });
      else toWs({ type: 'reply', id: parts[0], status: parts[1], payload: unesc(parts.slice(2).join('\t')) });
    }
  });
  agent.on('error', e => { toWs({ type: 'error', message: 'agentd: ' + e.message }); cleanup(); });
  agent.on('close', () => { toWs({ type: 'gateway', event: 'closed' }); cleanup(); });

  socket.on('data', chunk => {
    wsBuf = Buffer.concat([wsBuf, chunk]);
    const { frames, close, consumed } = decodeFrames(wsBuf);
    if (consumed !== undefined) wsBuf = wsBuf.subarray(consumed);
    for (const f of frames) {
      if (f.opcode === 8) { cleanup(); return; }
      if (f.opcode === 9) { try { socket.write(encodeFrame(f.data, 10)); } catch {} continue; }
      if (f.opcode !== 1) continue;
      let msg;
      try { msg = JSON.parse(f.data.toString('utf8')); } catch { continue; }
      // {id, cmd, payload}  ->  "<id>\t<cmd>\t<payload>"
      //
      // agentd splits with proto::split(line, '\t', 3), which puts everything after
      // the second tab into the payload - so a tab INSIDE the payload is safe and
      // must NOT be escaped here. Only id and cmd need sanitising, because they are
      // the fields that would shift. (The reverse direction is different: agentd
      // escapes its fields because gateway cannot know where a record ends.)
      const rid = String(msg.id ?? Date.now()).replace(/[\t\r\n]/g, '');
      const cmd = String(msg.cmd ?? '').replace(/[\t\r\n]/g, '');
      if (!cmd) continue;
      const payload = typeof msg.payload === 'string' ? msg.payload : JSON.stringify(msg.payload ?? '');
      // A payload containing a newline WOULD break the record, since agentd reads
      // line by line. JSON.stringify never emits one; a raw string might.
      toAgent(rid + '\t' + cmd + '\t' + payload.replace(/[\r\n]/g, ' '));
    }
    if (close) cleanup();
  });

  const timer = setInterval(() => { try { socket.write(encodeFrame(Buffer.alloc(0), 9)); } catch {} }, 30000);

  function cleanup() {
    if (closed) return;
    closed = true; clearInterval(timer);
    try { agent.destroy(); } catch {}
    try { socket.destroy(); } catch {}
  }
  socket.on('error', cleanup);
  socket.on('close', cleanup);
});

server.listen(PORT, '127.0.0.1', () => console.log('b3d gateway on 127.0.0.1:' + PORT + ' -> ' + SOCK));
