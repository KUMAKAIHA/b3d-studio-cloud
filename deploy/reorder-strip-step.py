#!/usr/bin/env python3
"""Move the "Remove the third-party printer helper" step to just before "Build".

It has to run before compilation because net-worker.js is a --pre-js that gets baked
into bambustudio.js. Left after Build it does nothing to the emitted bundle, which is
exactly the trap that kept the download prompt alive.
"""
import sys, pathlib

p = pathlib.Path(sys.argv[1])
lines = p.read_text(encoding="utf-8").splitlines(keepends=True)

def index_of(name):
    for i, l in enumerate(lines):
        if l.strip() == "- name: " + name:
            return i
    return None

start = index_of("Remove the third-party printer helper")
build = index_of("Build")
if start is None or build is None:
    print("FAIL: could not find the steps"); sys.exit(1)
if start < build:
    print("  already before Build; nothing to do")
    sys.exit(0)

# The block runs from its first comment line (contiguous # lines above the name) to the
# line before the next step.
while start > 0 and lines[start - 1].lstrip().startswith("#"):
    start -= 1
end = start
while end < len(lines) and not (end > start and lines[end].lstrip().startswith("- name:")):
    end += 1
block = lines[start:end]

rest = lines[:start] + lines[end:]
# Recompute the Build index in the shortened list.
b2 = None
for i, l in enumerate(rest):
    if l.strip() == "- name: Build":
        b2 = i; break
if b2 is None:
    print("FAIL: Build vanished after removal"); sys.exit(1)

out = rest[:b2] + block + rest[b2:]
p.write_text("".join(out), encoding="utf-8")
print("  moved %d lines of the strip step to before Build" % len(block))