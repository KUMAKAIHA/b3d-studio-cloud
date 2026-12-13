const tls = require('node:tls');
const fs = require('node:fs');
const net = require('node:net');
// Transparent TLS recorder for api.bambulab.cn.
// Purpose: the plugin's own strings are obfuscated, so the only way to learn which route it requests is to
// observe the request. This terminates TLS with a local cert, logs the request line and Host header, then
// forwards the same bytes to the REAL api over TLS so the plugin keeps working unchanged.
const KEY = fs.readFileSync('/tmp/tls/key.pem');
const CERT = fs.readFileSync('/tmp/tls/cert.pem');
const LOG = '/tmp/tls/capture.log';
const REAL = { host: '111.170.26.204', port: 443 };  // the api's IPv4, resolved before the hosts change

function log(line) { fs.appendFileSync(LOG, new Date().toISOString() + ' ' + line + '\n'); }

tls.createServer({ key: KEY, cert: CERT }, (sock) => {
  let buf = '';
  let announced = false;
  sock.on('data', (d) => {
    if (!announced) {
      buf += d.toString('latin1');
      const nl = buf.indexOf('\r\n');
      if (nl > 0) {
        const line = buf.slice(0, nl);
        log('REQ ' + line);
        announced = true;
      }
    }
  });
  sock.on('error', (e) => log('CLIENT_ERR ' + e.message));

  const up = tls.connect({ host: REAL.host, port: REAL.port, servername: 'api.bambulab.cn', rejectUnauthorized: false }, () => {
    up.pipe(sock); sock.pipe(up);
  });
  up.on('error', (e) => { log('UPSTREAM_ERR ' + e.message); try { sock.destroy(); } catch {} });
}).listen(443, '127.0.0.1', () => log('LISTEN 127.0.0.1:443 -> ' + REAL.host + ':443'));