#!/usr/bin/env python3
"""Provide env.glBufferSubData to a bundle whose js glue omits it.

Measured on two real bundles:

  working bundle (wasm 64009438):
      ... var _glBufferSubData=_emscripten_glBufferSubData; ...      (present)
  CI bundle (wasm 64466998):
      only webglBufferSubData call sites, no _glBufferSubData at all

The CI wasm imports env.glBufferSubData (it asked for import #179), the js never
defines it, so instantiation fails with

    LinkError: Import #179 "env" "glBufferSubData": function import requires a callable

and the GUI stops at 2 canvases with "null function or function signature mismatch"
in the pthread worker.

This appends the missing definition, using the webglBufferSubData helper that IS
present in both bundles. Idempotent and verified by reading the file back.
"""
import sys, pathlib

SENTINEL = "/*b3d-glBufferSubData-shim*/"
SHIM = "".join([
    SENTINEL,
    ";var _emscripten_glBufferSubData=function(target,offset,size,data){",
    "offset>>>=0;size>>>=0;data>>>=0;",
    "return webglBufferSubData(target,offset,size,data)};",
    "var _glBufferSubData=_emscripten_glBufferSubData;",
])

def patch(path):
    p = pathlib.Path(path)
    s = p.read_text(encoding="utf-8", errors="surrogateescape")
    if SENTINEL in s:
        print("PASS  already shimmed :: %s" % path)
        return True
    if "_glBufferSubData=_emscripten_glBufferSubData" in s:
        print("PASS  already defines _glBufferSubData, nothing to do :: %s" % path)
        return True
    if "var webglBufferSubData=" not in s:
        print("FAIL  webglBufferSubData helper missing; cannot build the shim :: %s" % path, file=sys.stderr)
        return False
    # Append after the marker so the helper exists; the GL export table is read lazily.
    anchor = "var UTF8Decoder="
    i = s.find(anchor)
    if i < 0:
        print("FAIL  anchor %r not found :: %s" % (anchor, path), file=sys.stderr)
        return False
    s2 = s[:i] + SHIM + ";" + s[i:]
    p.write_text(s2, encoding="utf-8", errors="surrogateescape")
    back = p.read_text(encoding="utf-8", errors="surrogateescape")
    if SENTINEL not in back or "_glBufferSubData=_emscripten_glBufferSubData" not in back:
        print("FAIL  write-verify failed :: %s" % path, file=sys.stderr)
        return False
    print("PASS  glBufferSubData shim installed :: %s" % path)
    return True

def main(argv):
    targets = [a for a in argv[1:] if not a.startswith("--")]
    if not targets:
        print("usage: gl-shim.py <bambustudio.js> [...]", file=sys.stderr)
        return 2
    ok = True
    for t in targets:
        ok = patch(t) and ok
    print()
    print("RESULT: " + ("ALL-PASS" if ok else "HAS-FAILURES"))
    return 0 if ok else 1

if __name__ == "__main__":
    sys.exit(main(sys.argv))
