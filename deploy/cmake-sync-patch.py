#!/usr/bin/env python3
"""Patch CMakeLists to include b3d-cloud.js as a pre-js AND a LINK_DEPENDS.

Avoid $ interpolation entirely: match on the tail of the path instead of the
full CMAKE_CURRENT_SOURCE_DIR expression, so no shell heredoc can mangle it.
"""
import sys, tempfile, shutil, pathlib, re

src = sys.argv[1]
dry = "--dry-run" in sys.argv
# Read the real file. An earlier version copied it to /tmp and edited the copy,
# then reported ALL-PASS while the original stayed untouched - the workflow's
# follow-up grep then failed with 0 matches. Never edit a copy and call it done.
target = pathlib.Path(src)
s = target.read_text()

LINK_JS_TAIL = "printer-link/lan-printer-link.js"
NEW_JS_TAIL  = "printer-link/b3d-cloud.js"

def report(name, ok, detail=""):
    print(("PASS  " if ok else "FAIL  ") + name + ((" :: " + detail) if detail else ""))
    return ok

ok = True
if NEW_JS_TAIL in s:
    ok &= report("already patched", True)
else:
    # 1. --pre-js : append a new argument AFTER the whole lan-printer-link one,
    #    INCLUDING its closing quote. The first version stopped matching at the file
    #    name, so the insertion landed before the existing closing quote and produced
    #    ... lan-printer-link.js""SHELL:--pre-js ... - two adjacent quotes that broke
    #    em++ argument parsing. The build then failed at link time with
    #    "FAILED: bambustudio.html", while the step still reported success because the
    #    whole build was piped into tail. Both halves of that are fixed now.
    pat = re.compile(r"(--pre-js [^\s\"]*" + re.escape(LINK_JS_TAIL) + r"\")")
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

# Write back only when something actually changed and everything passed.
if not ok:
    print()
    print("RESULT: HAS-FAILURES (file left untouched)")
    sys.exit(1)

d = s
if not dry:
    target.write_text(d)
    # Read it back: a patch that cannot be observed on disk did not happen.
    back = target.read_text()
    if NEW_JS_TAIL not in back:
        print()
        print("RESULT: WRITE-VERIFY-FAILED")
        sys.exit(1)
    print("wrote %d bytes to %s" % (len(back), target))

print()
# The checks above accumulate into ok, and this line used to print ALL-PASS and
# exit 0 regardless of it. That made every ALL-PASS in the logs meaningless: the
# script could fail every check and still report success, and CI would carry on to a
# build that failed much later with a confusing link error. That is exactly what
# happened in milestone 125 - the message said ALL-PASS while the injected
# arguments were malformed.
if ok:
    print("RESULT: ALL-PASS")
    sys.exit(0)
print("RESULT: FAILED - at least one check did not pass")
sys.exit(1)