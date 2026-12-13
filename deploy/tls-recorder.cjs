const tls = require('node:tls');
const fs = require('node:fs');
// Recorder v4: logs EVERY request on a connection, not just the first.
//
// v3 logged the first request only (a `reqLogged` latch). With keep-alive that hid every later request,
// which is why the device-list call never appeared even though the API's own 404 body - byte-identical to
// what the plugin returned - proved it was really asked. An instrument that cannot see the request it was
// built to find is worse than none: it makes a real call look absent.
//
// Also logs each response, and optionally rewrites /user/bind_list -> /user/bind (REWRITE=1) to test
// whether the route rename is the whole problem while keeping the plugin's own Authorization header.
const KEY = fs.readFileSync('/tmp/tls/key.pem');
const CERT = fs.readFileSync('/tmp/tls/cert.pem');
const LOG = '/tmp/tls/capture4.log';
const REAL = { host: '111.170.26.204', port: 443 };
const DO_REWRITE = process.env.REWRITE === '1';

const log = (s) => fs.appendFileSync(LOG, new Date().toISOString() + ' ' + s + '\n');

function describeAuth(head) {
  const m = head.match(/\r\nauthorization:\s*([^\r\n]*)/i);
  if (!m) return 'ABSENT';
  const raw = m[1].trim();
  const sp = raw.indexOf(' ');
  const scheme = sp > 0 ? raw.slice(0, sp) : '(none)';
  const value = sp > 0 ? raw.slice(sp + 1) : raw;
  let h = 0;
  for (let i = 0; i < value.length; i++) h = (h * 31 + value.charCodeAt(i)) | 0;
  return scheme + ' len=' + value.length + ' fp=' + (h >>> 0).toString(16).padStart(8, '0');
}

tls.createServer({ key: KEY, cert: CERT }, (client) => {
  let buf = '';
  const up = tls.connect({ host: REAL.host, port: REAL.port, servername: 'api.bambulab.cn', rejectUnauthorized: false });
  up.on('error', (e) => { log('UP_ERR ' + e.message); try { client.destroy(); } catch {} });
  client.on('error', () => {});

  client.on('data', (d) => {
    buf += d.toString('latin1');
    // emit one log line per complete header block; keep the rest buffered
    for (;;) {
      const end = buf.indexOf('\r\n\r\n');
      if (end < 0) break;
      let head = buf.slice(0, end);
      const bodyStart = end + 4;
      // content-length body, if any, to slice it off before the next request
      const clm = head.match(/\r\ncontent-length:\s*(\d+)/i);
      const need = bodyStart + (clm ? parseInt(clm[1], 10) : 0);
      if (buf.length < need) break;
      const tail = buf.slice(need);
      let firstLine = head.slice(0, head.indexOf('\r\n'));
      if (DO_REWRITE) {
        const p = firstLine.split(' ');
        if (p[1] && p[1].includes('/user/bind_list')) {
          p[1] = p[1].replace('/user/bind_list', '/user/bind');
          const fixedLine = p.join(' ');
          head = head.replace(firstLine, fixedLine);
          firstLine = fixedLine;
          log('REWRITE -> ' + p[1]);
        }
      }
      log('REQ  ' + firstLine);
      log('     AUTH ' + describeAuth(head));
      up.write(Buffer.from(head + '\r\n\r\n', 'latin1'));
      if (clm) up.write(Buffer.from(buf.slice(bodyStart, need), 'latin1'));
      buf = tail;
    }
  });

  let rbuf = '';
  up.on('data', (d) => {
    rbuf += d.toString('latin1');
    for (;;) {
      const nl = rbuf.indexOf('\r\n');
      if (nl < 0) break;
      log('RESP ' + rbuf.slice(0, nl));
      rbuf = rbuf.slice(nl + 2);
    }
    client.write(d);
  });
  client.on('close', () => { try { up.end(); } catch {} });
  up.on('close', () => { try { client.end(); } catch {} });
}).listen(443, '127.0.0.1', () => log('LISTEN v4 every-request rewrite=' + (DO_REWRITE ? 'on' : 'off')));