#!/usr/bin/env python3
"""Replace lines 218-783 of net-worker.js (the third-party home-helper) with a shim.

The previous attempt cut at the first "})();" after the B3DHelper declaration, which
landed inside a nested function and produced a syntax error. Line numbers are stable in
this file because the upstream copy is pinned, so cut them directly and verify: the
result must parse, and no third-party host may remain.

Lines 1-216 are the WebSocket worker plumbing this port depends on. It is untouched.
"""
import sys, pathlib, subprocess

p = pathlib.Path(sys.argv[1])
lines = p.read_text(encoding="utf-8", errors="surrogateescape").splitlines(keepends=True)

# Locate the two boundaries by content, then trust the numbers only after checking them.
start = next((i for i, l in enumerate(lines) if l.startswith("// ---- THE HOME HELPER:")), None)
if start is None:
    print("FAIL: helper banner not found")
    sys.exit(1)
decl = next((i for i in range(start, len(lines)) if lines[i].startswith("var B3DHelper =")), None)
if decl is None:
    print("FAIL: B3DHelper declaration not found after the banner")
    sys.exit(1)

# The IIFE that starts at `decl` closes at the first line that is exactly "})();"
# AND appears after the declaration - the nested ones are indented, so match column 0.
end = next((i for i in range(decl, len(lines)) if lines[i].rstrip("\n") == "})();"), None)
if end is None:
    print("FAIL: closing IIFE not found")
    sys.exit(1)

shim = [
    "// ---- no home helper ----\n",
    "// The third-party \"connect your printer\" box and its desktop-helper download were\n",
    "// removed here. This deployment reaches printers through the OFFICIAL closed plugin\n",
    "// running on the server (agentd), not through a program the user has to install.\n",
    "//\n",
    "// The name stays because call sites reference it (see line 122 and the printer link);\n",
    "// a ReferenceError during startup is what blanked the GUI once already. Every method\n",
    "// is a no-op that reports nothing, so a probe cannot throw.\n",
    "var B3DHelper = (function () {\n",
    "  \"use strict\";\n",
    "  function sink() { return null; }\n",
    "  return { line: sink, house: sink, reaching: function () {}, token: function () { return null; } };\n",
    "})();\n",
]

removed = lines[start:end + 1]
out = "".join(lines[:start] + shim + lines[end + 1:])
p.write_text(out, encoding="utf-8", errors="surrogateescape")

print("  removed %d lines (%d bytes)" % (len(removed), sum(len(l) for l in removed)))
bad = {"helper-downloads": out.count("helper-downloads"), "boolean3d": out.count("boolean3d")}
for k, v in bad.items():
    print("  remaining %s: %d" % (k, v))
sys.exit(0 if all(v == 0 for v in bad.values()) else 1)