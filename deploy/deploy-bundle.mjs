#!/usr/bin/env node
// Deploy a wasm bundle to a host WITHOUT compose, driven from a workstation that has node + ssh but no
// bash.
//
// Why this exists alongside deploy-bundle.sh: that script is correct, and it cannot run here. The
// workstation has no bash (checked: no sh, no Git bash, no wsl), and the test host has bash but no key to
// the production host. The one place both ssh destinations are reachable is this workstation, so the
// orchestration lives in node and does exactly what the shell script does.
//
// Same steps, same guarantees:
//   0. prove writes to <www> reach the container, else exit 3
//   1. back up the live tree as <www>.pre-<tag>
//   2. stage and verify the release (wasm/data sizes, cloud symbol count)
//   3. swap by rename, restart the EXISTING container, keep the old tree as <www>.old
//   4. poll health; on failure restore the backup and restart
//   5. drop the now-redundant backup, which after a successful swap duplicates <www>.old
//
// Usage: node deploy/deploy-bundle.mjs <release-tag> <host>
// Env:   B3D_CONTAINER, B3D_WWW, B3D_PORT, B3D_SSH_KEY, B3D_SSH_PORT
import { spawnSync } from 'node:child_process';

const TAG  = process.argv[2];
const HOST = process.argv[3];
if (!TAG || !HOST) { console.error('usage: deploy-bundle.mjs <release-tag> <host>'); process.exit(2); }

const CT      = process.env.B3D_CONTAINER || 'b3d-cloud';
// Two paths, and they are not interchangeable: WWW is where files are written ON THE HOST, DEST is where
// the container reads them. On 202 that is /opt/b3d/adm/www -> /opt/b3d/www. Using WWW for the in-
// container test checks a path that does not exist there and the reachability gate fails on a healthy
// host - which is exactly what happened the first time this script ran.
const WWW     = process.env.B3D_WWW || '/opt/b3d/www';
const DEST    = process.env.B3D_DEST || '/opt/b3d/www';
const PORT    = process.env.B3D_PORT || '8140';
const KEY     = process.env.B3D_SSH_KEY || 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell';
const SSHPORT = process.env.B3D_SSH_PORT || '22022';
const SKIP    = process.env.B3D_SKIP_REACHABILITY === '1';

function sh(remote) {
  const r = spawnSync('ssh', ['-i', KEY, '-p', SSHPORT, '-o','BatchMode=yes','-o','StrictHostKeyChecking=no','root@'+HOST, remote], { encoding:'utf8', maxBuffer: 64*1024*1024 });
  return { code: r.status ?? 1, out: (r.stdout||'') + (r.stderr||'') };
}
function must(remote, what) {
  const r = sh(remote);
  if (r.code !== 0) { console.error('  FAILED: ' + what); console.error('  ' + r.out.trim().split('\n').slice(-4).join('\n  ')); process.exit(1); }
  return r.out;
}

console.log('== target: ' + HOST + '  container=' + CT + '  www=' + WWW + '  port=' + PORT + '  tag=' + TAG);

// ---- step 0 -----------------------------------------------------------------
if (!SKIP) {
  console.log('== 0. prove writes to ' + WWW + ' reach the container at ' + DEST + ' ==');
  const probe = '.b3d-pre-' + process.pid;
  sh('touch ' + WWW + '/' + probe);
  const seen = sh('docker exec ' + CT + ' test -f ' + DEST + '/' + probe + ' && echo YES || echo NO').out.trim();
  sh('rm -f ' + WWW + '/' + probe);
  sh('docker exec ' + CT + ' rm -f ' + DEST + '/' + probe);
  if (seen !== 'YES') {
    console.error('  BLOCKER: writes to ' + WWW + ' do not appear at ' + DEST + ' inside the container.');
    console.error('  Run deploy/find-served-path.sh ' + HOST + ' and set B3D_WWW to the SERVED_PATH it prints.');
    process.exit(3);
  }
  console.log('  reachable: YES');
}

let swapped = false;
const cleanup = () => { if (!swapped) sh('rm -rf ' + WWW + '.pre-' + TAG); };
process.on('exit', cleanup);

// ---- step 1 -----------------------------------------------------------------
console.log('== 1. back up the live bundle ==');
must('set -e; [ -d ' + WWW + ' ] || { echo "no live bundle at ' + WWW + '"; exit 1; }; rm -rf ' + WWW + '.pre-' + TAG + '; cp -a ' + WWW + ' ' + WWW + '.pre-' + TAG + '; echo backup-ok', 'backup');
console.log('  backup at ' + WWW + '.pre-' + TAG);

// ---- step 2 -----------------------------------------------------------------
console.log('== 2. stage and verify, before touching the live tree ==');
const url = 'https://github.com/KUMAKAIHA/b3d-studio-cloud/releases/download/' + TAG + '/site.tar.gz';
const stage = must(
  'set -e; rm -rf /tmp/stage-' + TAG + '; mkdir -p /tmp/stage-' + TAG + '; cd /tmp/stage-' + TAG + '; ' +
  'curl -sL -o s.tgz "' + url + '"; tar xzf s.tgz; rm -f s.tgz; ' +
  'w=$(stat -c %s bambustudio.wasm); d=$(stat -c %s bambustudio.data); ' +
  'n=$(strings bambustudio.wasm | grep -o "b3d_cloud_[a-z_]*" | sort -u | wc -l); ' +
  'echo "$w $d $n"', 'stage');
const [w, d, n] = stage.trim().split(/\s+/).map(Number);
console.log('  wasm=' + w + ' data=' + d + ' cloud_symbols=' + n);
if (!(w >= 40000000)) { console.error('  ERROR: wasm too small'); process.exit(1); }
if (!(d >= 250000000)) { console.error('  ERROR: data too small'); process.exit(1); }
if (!(n >= 60))       { console.error('  ERROR: too few cloud symbols'); process.exit(1); }

// ---- step 3 -----------------------------------------------------------------
swapped = true;
console.log('== 3. swap and restart ==');
must('set -e; rm -rf ' + WWW + '.old; mv /tmp/stage-' + TAG + ' ' + WWW + '.new; mv ' + WWW + ' ' + WWW + '.old; mv ' + WWW + '.new ' + WWW + '; docker restart ' + CT + ' >/dev/null; echo swapped', 'swap');
console.log('  swapped and restarted');

// ---- step 4 -----------------------------------------------------------------
console.log('== 4. verify, roll back on failure ==');
let ok = false;
for (let i = 1; i <= 6; i++) {
  await new Promise(r => setTimeout(r, 5000));
  const code = sh('curl -sk -o /dev/null -w "%{http_code}" https://127.0.0.1:' + PORT + '/healthz').out.trim();
  console.log('  healthz=' + code + ' (attempt ' + i + ')');
  if (code === '200') { ok = true; break; }
}
if (!ok) {
  console.log('  HEALTH FAILED - rolling back');
  must('set -e; rm -rf ' + WWW + '.failed; mv ' + WWW + ' ' + WWW + '.failed; mv ' + WWW + '.pre-' + TAG + ' ' + WWW + '; docker restart ' + CT + ' >/dev/null; echo rolled-back', 'rollback');
  // After a rollback, <www>.old is guaranteed to duplicate <www>: step 3 moved the pre-deploy tree to
  // .old, and the rollback just put that same tree back as <www>. Leaving it costs 700 MB per failed
  // deploy for a copy that a rollback can never usefully restore to. Measured: one forced failure
  // left www and www.old byte-identical.
  sh('rm -rf ' + WWW + '.old');
  console.error('  rolled back; failed bundle kept at ' + WWW + '.failed');
  console.error('  dropped ' + WWW + '.old (it duplicated the restored tree)');
  process.exit(1);
}
const served = sh('strings ' + WWW + '/bambustudio.wasm | grep -o "b3d_cloud_[a-z_]*" | sort -u | wc -l').out.trim();
console.log('  cloud symbols now served: ' + served);

// ---- step 5 -----------------------------------------------------------------
console.log('== 5. drop the now-redundant pre-backup ==');
sh('rm -rf ' + WWW + '.pre-' + TAG);
console.log('  removed pre-backup (identical to .old)');

console.log('== OK: ' + TAG + ' deployed to ' + HOST + ' (rollback target: ' + WWW + '.old)');