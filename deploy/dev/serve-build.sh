#!/bin/bash
# Serve the bundle on the build host for the puller.
# COOP/COEP are required: the wasm build uses pthreads and SharedArrayBuffer.
set -eu
DIR="${DIR:-/opt/b3dwork/bgui}"
PORT="${PORT:-8901}"
cd "$DIR"
exec python3 - <<'PY'
import http.server, socketserver, os
DIR = os.environ.get('DIR', '/opt/b3dwork/bgui')
PORT = int(os.environ.get('PORT', '8901'))
os.chdir(DIR)

class H(http.server.SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header('Cross-Origin-Opener-Policy', 'same-origin')
        self.send_header('Cross-Origin-Embedder-Policy', 'require-corp')
        self.send_header('Cross-Origin-Resource-Policy', 'cross-origin')
        self.send_header('Cache-Control', 'no-store')
        super().end_headers()
    def log_message(self, fmt, *a):
        print("%s - %s" % (self.address_string(), fmt % a), flush=True)

socketserver.TCPServer.allow_reuse_address = True
with socketserver.ThreadingTCPServer(('0.0.0.0', PORT), H) as httpd:
    print('serving %s on %d' % (DIR, PORT), flush=True)
    httpd.serve_forever()
PY
