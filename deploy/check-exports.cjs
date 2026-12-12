#!/usr/bin/env node
/* Fail fast when a wasm export cannot exist.
 *
 * A function listed in EXPORTED_FUNCTIONS must emit a plain C symbol with external linkage.
 * Two conditions break that, and both are silent until the final link:
 *   1. the definition is not extern "C"  -> C++ mangling, wasm-ld looks for an unadorned name
 *   2. the definition has internal linkage (static, or inside an anonymous namespace)
 *
 * Caught b3d_cloud_get_mw_user_preference: takes std::function<void(std::string)> by value, cannot be
 * extern "C", was listed as an export anyway. The 66-export build then died at "FAILED:
 * bambustudio.html" with no error text, because the reporting block was itself unreachable.
 */
const fs = require("fs");
const path = require("path");
const ROOT = path.resolve(__dirname, "..");
const BRIDGE = path.join(ROOT, "wasm-bridge", "lan_printer_agent.cpp");
const PATCH = path.join(ROOT, "deploy", "cmake-sync-patch.py");

const patchSrc = fs.readFileSync(PATCH, "utf8");
const m = patchSrc.match(/CLOUD_EXPORTS\s*=\s*\[([\s\S]*?)\]/);
if (!m) { console.error("ERROR: CLOUD_EXPORTS not found"); process.exit(1); }
const body = m[1].replace(/#[^\n]*/g, "");
const names = [...body.matchAll(/"(_b3d_cloud_[a-z_]+)"/g)].map(x => x[1]);

const text = fs.readFileSync(BRIDGE, "utf8");
const lines = text.split("\n");
const bad = [];
for (const name of names) {
  const fn = name.slice(1);
  let found = -1;
  for (let i = 0; i < lines.length; i++) {
    const re = new RegExp("\\b" + fn + "\\s*\\(");
    if (re.test(lines[i]) && !/^\s*\/\//.test(lines[i])) { found = i; break; }
  }
  if (found < 0) { bad.push([fn, "not defined in the bridge"]); continue; }
  if (!/extern\s+"C"/.test(lines[found])) {
    bad.push([fn, "definition is not extern \"C\" -> mangled symbol, not exportable"]);
  }
}

console.log("exports checked: " + names.length);
if (bad.length) {
  for (const [fn, why] of bad) console.error("  UNEXPORTABLE " + fn + ": " + why);
  process.exit(1);
}
console.log("all exports have C linkage");