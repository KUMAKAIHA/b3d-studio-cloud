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

# The upstream reference deployment (slicers.boolean3d.com/bambu/2.09.02.62-24/) does
# not ship a printer link at all: its /printer-link/lan-printer-link.js is 404, and
# because B3DHelper.line() is never called, its "Connect your printer" box with the
# third-party helper download never appears. Its bambustudio.js still CONTAINS that
# code - it simply is never driven.
#
# That is the cleanest fix for the same symptom here, and it does not require patching
# upstream files: drop the printer link from the pre-js list entirely. The cloud bridge
# is injected separately and does not depend on it.
# KEEP the printer link and ADD the cloud bridge after it. This is what the tree that
# produced the only bundle known to render 37 canvases does (/opt/b3dwork/browser-build/
# CMakeLists.txt line 612):
#
#   "...lan-printer-link.js "SHELL:--pre-js .../b3d-cloud.js"" "SHELL:--pre-js .../script-door.js"
#
# The earlier setting here was True ("replace the link"), which produced
#
#   "...lan-printer-link.js" "SHELL:--pre-js .../script-door.js"
#
# a different em++ argument list - and every bundle built that way stops at 2 canvases
# with a runtime signature mismatch. The two CMakeLists differ by exactly this line.
DROP_LINK = False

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
        if DROP_LINK:
            # Replace the printer link with the cloud bridge, keeping the surrounding
            # quoting intact. The link is what drives B3DHelper.line(), so removing it
            # is what stops the third-party download box - the same thing the upstream
            # reference deployment does by simply not shipping the file.
            # Keep the ORIGINAL surrounding quote. The regex captures the closing
            # quote as part of the match, so a naive slice drops it and em++ receives
            #     --pre-js ${...}/b3d-cloud.js"      (opening quote missing)
            # which CMake reports as
            #     Parse error. Function missing ending ")". Unterminated string
            # and the whole build dies at configure time, 78 minutes in.
            m2 = m.group(1)
            quoted = m2.endswith(chr(34))
            body = m2[:-1] if quoted else m2
            new_arg = body[:body.rindex("/") + 1] + "b3d-cloud.js"
            s = s[:m.start()] + new_arg + (chr(34) if quoted else "") + s[m.end():]
            ok &= report("printer link replaced by cloud bridge", True, new_arg)
        else:
            s = s[:m.end()] + " \"SHELL:--pre-js ${CMAKE_CURRENT_SOURCE_DIR}/" + NEW_JS_TAIL + "\"" + s[m.end():]
            ok &= report("pre-js injected", True)
    else:
        ok &= report("pre-js injection", False, "lan-printer-link.js not found")

    # 2. LINK_DEPENDS : same tail appears in the DEPENDS list. With DROP_LINK the link
    #    is replaced there too, so the link file is neither compiled in nor a dependency.
    if "LINK_DEPENDS" in s:
        if DROP_LINK:
            s2 = s.replace("\"${CMAKE_CURRENT_SOURCE_DIR}/" + LINK_JS_TAIL + "\"",
                           "\"${CMAKE_CURRENT_SOURCE_DIR}/" + NEW_JS_TAIL + "\"", 1)
            what = "LINK_DEPENDS replaced"
        else:
            s2 = s.replace("\"${CMAKE_CURRENT_SOURCE_DIR}/" + LINK_JS_TAIL + "\"",
                           "\"${CMAKE_CURRENT_SOURCE_DIR}/" + LINK_JS_TAIL + "\" \"${CMAKE_CURRENT_SOURCE_DIR}/" + NEW_JS_TAIL + "\"", 1)
            what = "LINK_DEPENDS injected"
        if s2 != s:
            s = s2
            ok &= report(what, True)
        else:
            ok &= report(what, False, "dep entry not matched")
    else:
        ok &= report("LINK_DEPENDS present", False)

d = s
ok &= report("b3d-cloud.js appears", NEW_JS_TAIL in d, str(d.count(NEW_JS_TAIL)) + "x")
head = d.split("--wrap=dlopen")[0]
ok &= report("pre-js before wrap flags", NEW_JS_TAIL in head)
dep_line = "".join(l for l in d.splitlines() if "LINK_DEPENDS" in l or NEW_JS_TAIL in l)
ok &= report("LINK_DEPENDS mentions it", NEW_JS_TAIL in dep_line)
if DROP_LINK:
    # The whole point: the printer link must be gone from the pre-js list, because that
    # list is what pulls in B3DHelper.line() and with it the third-party download box.
    prejs_line = "".join(l for l in d.splitlines() if "--pre-js" in l and "printer-link" in l)
    ok &= report("printer link removed from pre-js", LINK_JS_TAIL not in d,
                 "still present" if LINK_JS_TAIL in d else "gone")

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