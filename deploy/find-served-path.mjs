#!/usr/bin/env node
// Resolve the host path that actually backs the container's site directory, and prove it with a write.
//
// Companion to deploy/find-served-path.sh, for workstations without bash. A container can mount its site
// directory two ways and they are not interchangeable:
//   bind    /some/host/dir -> /opt/b3d/www    writes to /some/host/dir ARE served
//   volume  <name>        -> /opt/b3d/www    the host dir of that name is a SEPARATE stale copy;
//                                            only the volume's _data path is served
//
// Run this before every deploy. Getting it wrong produces a deploy that stages, verifies, swaps, restarts
// and reports success while the served bundle never changes.
//
// Usage: node deploy/find-served-path.mjs <host> [container]
import { spawnSync } from 'node:child_process';

const HOST = process.argv[2];
if (!HOST) { console.error('usage: find-served-path.mjs <host> [container]'); process.exit(2); }
const CT = process.argv[3] || (HOST.endsWith('.211') ? 'b3d-cloud' : 'b3d-adm');
const KEY = process.env.B3D_SSH_KEY || 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell';
const SSHPORT = process.env.B3D_SSH_PORT || '22022';
const DEST = process.env.B3D_DEST || '/opt/b3d/www';

function sh(remote) {
  const r = spawnSync('ssh', ['-i', KEY, '-p', SSHPORT, '-o','BatchMode=yes','-o','StrictHostKeyChecking=no','root@'+HOST, remote], { encoding:'utf8', maxBuffer: 16*1024*1024 });
  return { code: r.status ?? 1, out: (r.stdout||'') + (r.stderr||'') };
}

console.log('== host ' + HOST + ', container ' + CT + ', destination ' + DEST);

const mnt = sh('docker inspect ' + CT + ' --format "{{range .Mounts}}{{if eq .Destination \\"' + DEST + '\\"}}{{.Type}}|{{.Source}}{{end}}{{end}}"').out.trim();
if (!mnt || !mnt.includes('|')) {
  console.error('  no mount found for ' + DEST + ' on ' + CT);
  console.error('  raw: ' + JSON.stringify(mnt));
  process.exit(2);
}
const [type, src] = mnt.split('|');
console.log('  type: ' + type);
console.log('  source: ' + src);

if (type !== 'bind' && type !== 'volume') {
  console.error('  unrecognised mount type - refusing to guess');
  process.exit(2);
}

const probe = '.b3d-served-' + process.pid;
sh('touch ' + src + '/' + probe);
const seen = sh('docker exec ' + CT + ' test -f ' + DEST + '/' + probe + ' && echo YES || echo NO').out.trim();
sh('rm -f ' + src + '/' + probe);
sh('docker exec ' + CT + ' rm -f ' + DEST + '/' + probe);

if (seen !== 'YES') {
  console.error('  writing to ' + src + ' did NOT appear in the container - refusing to report a path');
  process.exit(1);
}
console.log('  writes to this path are served: YES');
console.log('');
console.log('  SERVED_PATH=' + src);
console.log('  USE: B3D_WWW=' + src);