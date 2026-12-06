import re, sys, shutil

src = "/tmp/v2.txt"
s = open(src).read()

# Remove the injected pre-js argument to get back to a clean CMakeLists.
INJ = ' "SHELL:--pre-js ${CMAKE_CURRENT_SOURCE_DIR}/printer-link/b3d-cloud.js"'
before = s.count(INJ)
s2 = s.replace(INJ, "")
print("removed injection:", before, "->", s2.count(INJ))

# also undo the LINK_DEPENDS insertion if present
LD = ' "${CMAKE_CURRENT_SOURCE_DIR}/printer-link/b3d-cloud.js"'
s2 = s2.replace(LD, "")

open("/tmp/clean.txt", "w").write(s2)
print("clean bytes:", len(s2))

# now show the clean segment
m = re.search(r"lan-printer-link\.js.{0,60}", s2)
print("clean segment:", repr(m.group(0)) if m else "not found")
print("clean has double-double:", '""' in (m.group(0) if m else ""))