// b3dadmin — session auth, account management, and runtime switches for the
// web BambuStudio deployment.
//
// Security properties, stated because they matter more than the code:
//
//  1. No plaintext credentials. Passwords are scrypt-hashed with a per-user salt;
//     the file is 0600 on the data volume.
//  2. Sessions are opaque random tokens in an HttpOnly + SameSite=Strict + Secure
//     cookie. Never in a URL, so they cannot leak through Referer or access logs.
//  3. nginx asks /admin/check on every request (auth_request). 2xx = allowed,
//     401 = go to /login, 403 = the app is switched off.
//  4. Switches are enforced server-side. Turning "app" off makes nginx 403 the whole
//     site regardless of any client state — a switch the client can ignore is not a
//     switch.
//  5. Everything expires: login sessions, accounts, and — the reason this exists —
//     the agent session directories that previously accumulated forever and could
//     hold a signed-in token indefinitely.
//
// The HTML lives in deploy/admin-login.html, deploy/admin-panel.html and
// deploy/admin-panel.js. It is NOT inlined here on purpose: two attempts to keep it
// inside template literals failed with nested-interpolation errors, and page markup
// belongs in a page.
import { createServer } from "node:http";
import { randomBytes, scryptSync, timingSafeEqual } from "node:crypto";
import { readFileSync, writeFileSync, existsSync, mkdirSync, readdirSync, statSync, rmSync } from "node:fs";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";

const HERE = dirname(fileURLToPath(import.meta.url));
const DATA = process.env.B3D_ADMIN_DATA || "/var/lib/b3d-admin";
const STATE = join(DATA, "state.json");
const USERS = join(DATA, "users.json");
const AGENTS = process.env.B3D_AGENTS_DIR || "/var/lib/b3d/agents";
const PORT = Number(process.env.B3D_ADMIN_PORT || 8300);
const COOKIE = "b3d_sid";

mkdirSync(DATA, { recursive: true });

const DEFAULTS = {
  loginRequired: true,
  appEnabled: true,
  allowRegistration: false,
  maxSessions: 10,
  sessionHours: 8,
  agentDirHours: 24,
  accountDays: 90,
};

function loadJSON(p, fallback) {
  try { return JSON.parse(readFileSync(p, "utf8")); } catch { return fallback; }
}
function saveJSON(p, v) {
  writeFileSync(p, JSON.stringify(v, null, 2), { mode: 0o600 });
}

let state = { ...DEFAULTS, ...loadJSON(STATE, {}) };
let users = loadJSON(USERS, []);
const sessions = new Map();

function persist() { saveJSON(STATE, state); saveJSON(USERS, users); }

function hashPassword(pw, salt) {
  const s = salt || randomBytes(16).toString("hex");
  return { salt: s, hash: scryptSync(pw, s, 64).toString("hex") };
}
function checkPassword(pw, rec) {
  if (!rec || !rec.salt || !rec.hash) return false;
  const h = scryptSync(pw, rec.salt, 64);
  const want = Buffer.from(rec.hash, "hex");
  return h.length === want.length && timingSafeEqual(h, want);
}

if (users.length === 0) {
  const u = process.env.B3D_ADMIN_USER || "admin";
  const p = process.env.B3D_ADMIN_PASS || randomBytes(9).toString("base64url");
  users.push({ user: u, ...hashPassword(p), role: "admin", created: Date.now(), expires: 0 });
  persist();
  console.log("[admin] first account: " + u + " / " + p);
  console.log("[admin] change it in the panel - it is not recoverable from disk");
}

function cookies(req) {
  const out = {};
  for (const part of (req.headers.cookie || "").split(";")) {
    const i = part.indexOf("=");
    if (i > 0) out[part.slice(0, i).trim()] = decodeURIComponent(part.slice(i + 1).trim());
  }
  return out;
}
function currentSession(req) {
  const t = cookies(req)[COOKIE];
  if (!t) return null;
  const s = sessions.get(t);
  if (!s) return null;
  if ((Date.now() - s.created) / 3600000 > state.sessionHours) { sessions.delete(t); return null; }
  s.seen = Date.now();
  return s;
}
function json(res, code, obj) {
  res.writeHead(code, { "content-type": "application/json", "cache-control": "no-store" });
  res.end(JSON.stringify(obj));
}
function readBody(req) {
  return new Promise(function (resolve) {
    let b = "";
    req.on("data", function (c) { if (b.length < 65536) b += c; });
    req.on("end", function () { try { resolve(JSON.parse(b || "{}")); } catch { resolve({}); } });
  });
}

function reap() {
  const now = Date.now();
  let killedSessions = 0, killedDirs = 0, killedUsers = 0;
  for (const [t, s] of sessions) {
    if ((now - s.created) / 3600000 > state.sessionHours) { sessions.delete(t); killedSessions++; }
  }
  const before = users.length;
  users = users.filter(function (u) { return !u.expires || u.expires > now; });
  killedUsers = before - users.length;
  if (existsSync(AGENTS)) {
    for (const name of readdirSync(AGENTS)) {
      const p = join(AGENTS, name);
      try {
        const st = statSync(p);
        if (!st.isDirectory()) continue;
        if ((now - st.mtimeMs) / 3600000 > state.agentDirHours) {
          rmSync(p, { recursive: true, force: true });
          killedDirs++;
        }
      } catch {}
    }
  }
  if (killedSessions || killedDirs || killedUsers) {
    console.log("[admin] reaper: " + killedSessions + " sessions, " + killedDirs + " dirs, " + killedUsers + " accounts");
  }
  return { killedSessions: killedSessions, killedDirs: killedDirs, killedUsers: killedUsers };
}
setInterval(reap, 300000).unref();

function page(name) {
  try { return readFileSync(join(HERE, name), "utf8"); }
  catch (e) { return "<h1>missing " + name + "</h1>"; }
}

const server = createServer(async function (req, res) {
  const p = new URL(req.url, "http://x").pathname;

  // nginx subrequest — the gate for every request to the app.
  if (p === "/admin/check") {
    if (!state.appEnabled) return res.writeHead(403).end();
    if (!state.loginRequired) return res.writeHead(204).end();
    if (!currentSession(req)) return res.writeHead(401).end();
    return res.writeHead(204).end();
  }

  // Machine-readable switch state, so the launcher can show a countdown or a closed
  // sign without an authenticated session.
  if (p === "/admin/api/public") {
    return json(res, 200, {
      loginRequired: state.loginRequired,
      appEnabled: state.appEnabled,
      allowRegistration: state.allowRegistration,
      sessionHours: state.sessionHours,
      activeSessions: sessions.size,
      maxSessions: state.maxSessions,
    });
  }

  if (p === "/admin/login" && req.method === "POST") {
    const body = await new Promise(function (resolve) {
      let b = "";
      req.on("data", function (c) { b += c; });
      req.on("end", function () { resolve(b); });
    });
    const f = new URLSearchParams(body);
    const user = (f.get("user") || "").trim();
    const pass = f.get("pass") || "";
    if (!state.appEnabled) { res.writeHead(302, { location: "/login?locked=1" }); return res.end(); }
    // A full table used to mean NOBODY could sign in for up to sessionHours (8 h): the handler
    // validated the password and then still refused, so the login page looked like a wrong-password
    // error. Ten logins - or ten real users - was enough to lock the deployment, and the only way out
    // was restarting the container to clear an in-memory Map.
    //
    // Evicting the oldest session instead keeps the service usable. The trade-off is explicit: a user
    // who has been idle longest loses their session when someone new arrives at capacity. That is
    // strictly better than refusing everyone, and it matches what maxSessions is for - a limit on
    // concurrent users, not a permanent cap on total logins.
    const rec = users.find(function (u) { return u.user === user; });
    if (!rec || !checkPassword(pass, rec)) { res.writeHead(302, { location: "/login?bad=1" }); return res.end(); }
    if (rec.expires && rec.expires < Date.now()) { res.writeHead(302, { location: "/login?bad=1" }); return res.end(); }
    // Only after the credentials are known good: evicting first would let anyone with a wrong
    // password log a real user out, which turns a capacity limit into a denial-of-service tool.
    if (sessions.size >= state.maxSessions) {
      const oldest = Array.from(sessions.entries()).sort(function (a, b) { return a[1].created - b[1].created; })[0];
      if (oldest) {
        sessions.delete(oldest[0]);
        console.log("[admin] evicted oldest session for " + oldest[1].user + " to admit " + user);
      }
    }
    const t = randomBytes(32).toString("hex");
    sessions.set(t, { user: rec.user, created: Date.now(), seen: Date.now() });
    res.writeHead(302, {
      location: "/admin",
      "set-cookie": COOKIE + "=" + t + "; HttpOnly; Secure; SameSite=Strict; Path=/; Max-Age=" + (state.sessionHours * 3600),
    });
    return res.end();
  }

  // Both spellings. The panel posts to /admin/api/logout while this handler only
  // answered /admin/logout, so "log out" returned 404 and the session stayed alive -
  // the button appeared to do nothing. Measured, then fixed; accepting both means the
  // two halves cannot drift apart again.
  if (p === "/admin/logout" || p === "/admin/api/logout") {
    const t = cookies(req)[COOKIE];
    if (t) sessions.delete(t);
    // A 204 for the fetch() caller, a redirect for a plain link. The panel then sends
    // the browser to /login itself, so returning a body would only confuse it.
    if (req.method === "POST") {
      res.writeHead(204, { "set-cookie": COOKIE + "=; HttpOnly; Secure; SameSite=Strict; Path=/; Max-Age=0" });
      return res.end();
    }
    res.writeHead(302, { location: "/login", "set-cookie": COOKIE + "=; HttpOnly; Secure; SameSite=Strict; Path=/; Max-Age=0" });
    return res.end();
  }

  if (p === "/login") {
    res.writeHead(200, { "content-type": "text/html; charset=utf-8", "cache-control": "no-store" });
    return res.end(page("admin-login.html"));
  }
  if (p === "/admin/panel.js") {
    res.writeHead(200, { "content-type": "application/javascript; charset=utf-8", "cache-control": "no-store" });
    return res.end(page("admin-panel.js"));
  }

  const s = currentSession(req);
  if (!s) { res.writeHead(302, { location: "/login" }); return res.end(); }
  const me = users.find(function (u) { return u.user === s.user; }) || {};

  if (p === "/admin") {
    // Only an admin gets the panel. Before this, every signed-in account - including
    // one just created with the default "user" role - was served the same page and saw
    // switches it had no right to flip. The POST handlers already refused them, so the
    // UI was lying rather than the server being open; both are fixed now.
    if (me.role !== "admin") {
      res.writeHead(200, { "content-type": "text/html; charset=utf-8", "cache-control": "no-store" });
      return res.end(page("admin-user.html"));
    }
    res.writeHead(200, { "content-type": "text/html; charset=utf-8", "cache-control": "no-store" });
    return res.end(page("admin-panel.html"));
  }

  if (p === "/admin/api/state" && req.method === "GET") {
    return json(res, 200, {
      user: s.user,
      role: me.role || "user",
      state: state,
      sessions: sessions.size,
      users: users.map(function (u) { return { user: u.user, role: u.role, created: u.created }; }),
    });
  }

  if (me.role !== "admin") return json(res, 403, { ok: false, error: "需要管理员" });

  if (p === "/admin/api/state" && req.method === "POST") {
    const body = await readBody(req);
    for (const k of Object.keys(DEFAULTS)) if (k in body) state[k] = body[k];
    persist();
    return json(res, 200, { ok: true, state: state });
  }

  if (p === "/admin/api/user" && req.method === "POST") {
    const b = await readBody(req);
    if (!b.user || !b.pass || b.pass.length < 6) return json(res, 400, { ok: false, error: "用户名不能为空，密码至少 6 位" });
    if (users.some(function (u) { return u.user === b.user; })) return json(res, 409, { ok: false, error: "用户已存在" });
    users.push({
      user: b.user, ...hashPassword(b.pass), role: "user", created: Date.now(),
      expires: state.accountDays ? Date.now() + state.accountDays * 86400000 : 0,
    });
    persist();
    return json(res, 200, { ok: true });
  }

  if (p === "/admin/api/user/delete" && req.method === "POST") {
    const b = await readBody(req);
    if (b.user === s.user) return json(res, 400, { ok: false, error: "不能删除自己" });
    users = users.filter(function (u) { return u.user !== b.user; });
    for (const [t, ss] of sessions) if (ss.user === b.user) sessions.delete(t);
    persist();
    return json(res, 200, { ok: true });
  }

  if (p === "/admin/api/reap" && req.method === "POST") {
    return json(res, 200, { ok: true, ...reap() });
  }

  res.writeHead(404).end("not found");
});

server.listen(PORT, "127.0.0.1", function () {
  console.log("[admin] listening on 127.0.0.1:" + PORT);
  console.log("[admin] loginRequired=" + state.loginRequired + " appEnabled=" + state.appEnabled + " maxSessions=" + state.maxSessions);
  reap();
});