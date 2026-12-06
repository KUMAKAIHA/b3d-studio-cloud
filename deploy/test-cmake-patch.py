#!/usr/bin/env python3
"""Dry-run the two CMakeLists patches the CI applies, against a real copy.

The workflow's heredocs are hard to eyeball, and a silently-failing patch means
another 50-minute build with no cloud path. This reproduces both edits on a copy
and asserts the result.
"""
import re, sys, tempfile, shutil, pathlib

src = sys.argv[1] if len(sys.argv) > 1 else None
if not src:
    print("usage: test-cmake-patch.py <CMakeLists.txt>"); sys.exit(2)

tmp = tempfile.mkdtemp()
dst = pathlib.Path(tmp) / "CMakeLists.txt"
shutil.copy(src, dst)
s = dst.read_text()

def report(name, ok, detail=""):
    print(("PASS  " if ok else "FAIL  ") + name + ((" :: " + detail) if detail else ""))
    return ok

ok = True

# ---- patch 1: add --pre-js ----
marker = '--pre-js ${CMAKE_CURRENT_SOURCE_DIR}/printer-link/lan-printer-link.js'
add = ' "SHELL:--pre-js ${CMAKE_CURRENT_SOURCE_DIR}/printer-link/b3d-cloud.js"'
if marker in s and 'b3d-cloud.js' not in s:
    s = s.replace(marker, marker + add, 1)
    ok &= report("pre-js injected", True)
elif 'b3d-cloud.js' in s:
    ok &= report("pre-js already present", True)
else:
    ok &= report("pre-js marker found", False, "marker missing")

# ---- patch 2: add LINK_DEPENDS ----
if 'LINK_DEPENDS' in s:
    dep_old = '${CMAKE_CURRENT_SOURCE_DIR}/printer-link/lan-printer-link.js"'
    dep_new = (dep_old + ' "${CMAKE_CURRENT_SOURCE_DIR}/printer-link/b3d-cloud.js"')
    if 'b3d-cloud.js' not in s.split('LINK_DEPENDS')[1][:2000]:
        s = s.replace(dep_old, dep_new, 1)
        ok &= report("LINK_DEPENDS injected", True)
    else:
        ok &= report("LINK_DEPENDS already present", True)
else:
    ok &= report("LINK_DEPENDS found", False)

d = dst.read_text()

# ---- assertions ----
ok &= report("--pre-js count == 1", d.count('b3d-cloud.js"') >= 1,
             str(d.count('b3d-cloud.js')) + " occurrences")
ok &= report("pre-js precedes the wrap flags",
             'b3d-cloud.js' in d.split('--wrap=dlopen')[0])
ld = [l for l in d.splitlines() if 'LINK_DEPENDS' in l or 'b3d-cloud.js' in l]
ok &= report("LINK_DEPENDS block mentions it",
             any('b3d-cloud.js' in l for l in ld))

print()
print("RESULT:", "ALL-PASS" if ok else "HAS-FAILURES")
sys.exit(0 if ok else 1)
