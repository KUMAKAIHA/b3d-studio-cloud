// Minimal WebSocket client for probing the gateway on Node 18 (no global WS).
// usage: node wsclient.mjs ws://127.0.0.1:8200/ cmd1 cmd2 ...
import net from 'node:net';
import crypto from 'node:crypto';

const [url, ...cmds] = process.argv.slice(2);
if (!url) { console.error('usage: node wsclient.mjs ws://host:port/ cmd...'); process.exit(2); }
const m = url.match(/^ws:\/\/([^/:]+):(\d+)(\/.*)?$/);
if (!m) { console.error('bad url'); process.exit(2); }
const [, host, port, path = '/'] = m;

const key = crypto.randomBytes(16).toString('base64');
const sock = net.createConnection(Number(port), host);
let handshook = false;
let buf = Buffer.alloc(0);
const replies = [];

function frame(text) {
  const payload = Buffer.from(text, 'utf8');
  const mask = crypto.randomBytes(4);
  let head;
  if (payload.length < 126) head = Buffer.from([0x81, 0x80 | payload.length]);
  else if (payload.length < 65536) { head = Buffer.alloc(4); head[0] = 0x81; head[1] = 0x80 | 126; head.writeUInt16BE(payload.length, 2); }
  else { head = Buffer.alloc(10); head[0] = 0x81; head[1] = 0x80 | 127; head.writeBigUInt64BE(BigInt(payload.length), 2); }
  const masked = Buffer.alloc(payload.length);
  for (let i = 0; i < payload.length; i++) masked[i] = payload[i] ^ mask[i & 3];
  return Buffer.concat([head, mask, masked]);
}

function parse() {
  let off = 0;
  while (off + 2 <= buf.length) {
    const b0 = buf[off], b1 = buf[off + 1];
    const opcode = b0 & 0x0f;
    let len = b1 & 0x7f, p = off + 2;
    if (len === 126) { if (p + 2 > buf.length) break; len = buf.readUInt16BE(p); p += 2; }
    else if (len === 127) { if (p + 8 > buf.length) break; len = Number(buf.readBigUInt64BE(p)); p += 8; }
    if (p + len > buf.length) break;
    const data = buf.subarray(p, p + len);
    off = p + len;
    if (opcode === 1) { try { replies.push(JSON.parse(data.toString('utf8'))); } catch {} }
    if (opcode === 8) { done(); return; }
  }
  buf = buf.subarray(off);
}

let finished = false;
function done() {
  if (finished) return;
  finished = true;
  replies.forEach(r => console.log(JSON.stringify(r)));
  const n = replies.filter(r => r.type === 'reply').length;
  console.log('REPLIES=' + n);
  sock.destroy();
  process.exit(n >= cmds.length ? 0 : 1);
}

sock.on('connect', () => {
  sock.write(
    'GET ' + path + ' HTTP/1.1\r\n' +
    'Host: ' + host + ':' + port + '\r\n' +
    'Upgrade: websocket\r\nConnection: Upgrade\r\n' +
    'Sec-WebSocket-Key: ' + key + '\r\nSec-WebSocket-Version: 13\r\n\r\n');
});

sock.on('data', chunk => {
  if (!handshook) {
    buf = Buffer.concat([buf, chunk]);
    const i = buf.indexOf('\r\n\r\n');
    if (i < 0) return;
    const head = buf.subarray(0, i).toString();
    if (!/101/.test(head)) { console.error('handshake failed: ' + head.split('\r\n')[0]); process.exit(1); }
    handshook = true;
    buf = buf.subarray(i + 4);
    cmds.forEach((c, n) => sock.write(frame(JSON.stringify({ id: String(n + 1), cmd: c, payload: '' }))));
  } else {
    buf = Buffer.concat([buf, chunk]);
  }
  if (handshook) parse();
});

sock.on('error', e => { console.error('socket error: ' + e.message); process.exit(1); });
setTimeout(() => { console.error('timeout'); done(); }, 20000);
