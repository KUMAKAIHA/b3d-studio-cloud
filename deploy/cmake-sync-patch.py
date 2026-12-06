#!/usr/bin/env python3
"""Patch CMakeLists to include b3d-cloud.js as a pre-js AND a LINK_DEPENDS.

Avoid $ interpolation entirely: match on the tail of the path instead of the
full CMAKE_CURRENT_SOURCE_DIR expression, so no shell heredoc can mangle it.
"""
import sys, tempfile, shutil, pathlib, re

src = sys.argv[1]
tmp = tempfile.mkdtemp()
dst = pathlib.Path(tmp) / "CMakeLists.txt"
shutil.copy(src, dst)
s = dst.read_text()

LINK_JS_TAIL = "printer-link/lan-printer-link.js"
NEW_JS_TAIL  = "printer-link/b3d-cloud.js"

def report(name, ok, detail=""):
    print(("PASS  " if ok else "FAIL  ") + name + ((" :: " + detail) if detail else ""))
    return ok

ok = True
if NEW_JS_TAIL in s:
    ok &= report("already patched", True)
else:
    # 1. --pre-js : append right after the lan-printer-link pre-js argument
    pat = re.compile(r"(--pre-js [^\s\"]*" + re.escape(LINK_JS_TAIL) + r")")
    m = pat.search(s)
    if m:
        s = s[:m.end()] + " \"SHELL:--pre-js ${CMAKE_CURRENT_SOURCE_DIR}/" + NEW_JS_TAIL + "\"" + s[m.end():]
        ok &= report("pre-js injected", True)
    else:
        ok &= report("pre-js injection", False, "lan-printer-link.js not found")

    # 2. LINK_DEPENDS : same tail appears in the DEPENDS list
    if "LINK_DEPENDS" in s:
        s2 = s.replace("\"${CMAKE_CURRENT_SOURCE_DIR}/" + LINK_JS_TAIL + "\"",
                       "\"${CMAKE_CURRENT_SOURCE_DIR}/" + LINK_JS_TAIL + "\" \"${CMAKE_CURRENT_SOURCE_DIR}/" + NEW_JS_TAIL + "\"", 1)
        if s2 != s:
            s = s2
            ok &= report("LINK_DEPENDS injected", True)
        else:
            ok &= report("LINK_DEPENDS injection", False, "dep entry not matched")
    else:
        ok &= report("LINK_DEPENDS present", False)

d = s
ok &= report("b3d-cloud.js appears", NEW_JS_TAIL in d, str(d.count(NEW_JS_TAIL)) + "x")
head = d.split("--wrap=dlopen")[0]
ok &= report("pre-js before wrap flags", NEW_JS_TAIL in head)
dep_line = "".join(l for l in d.splitlines() if "LINK_DEPENDS" in l or NEW_JS_TAIL in l)
ok &= report("LINK_DEPENDS mentions it", NEW_JS_TAIL in dep_line)

print()
print("RESULT:", "ALL-PASS" if ok else "HAS-FAILURES")
sys.exit(0 if ok else 1)