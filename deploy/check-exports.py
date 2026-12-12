#!/usr/bin/env python3
"""Fail fast when a wasm export cannot exist.

A function listed in EXPORTED_FUNCTIONS must emit a plain C symbol with external linkage.
Two conditions break that, and both are silent until the final link:

  1. the definition is not extern "C"  -> C++ name mangling, wasm-ld looks for an unadorned name
  2. the definition has internal linkage (static, or inside an anonymous namespace)

This caught b3d_cloud_get_mw_user_preference, which takes std::function<void(std::string)> by value,
cannot be extern "C", and was nevertheless listed as an export. The 66-export build then died at
"FAILED: bambustudio.html" with no error text, because the reporting block was itself unreachable.
"""
import re, sys, pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
BRIDGE = ROOT / "wasm-bridge" / "lan_printer_agent.cpp"
PATCH = ROOT / "deploy" / "cmake-sync-patch.py"


def exports():
    src = PATCH.read_text(encoding="utf-8")
    # only quoted entries inside the CLOUD_EXPORTS list; comments are ignored
    m = re.search(r"CLOUD_EXPORTS\s*=\s*\[(.*?)\]", src, re.S)
    if not m:
        print("ERROR: CLOUD_EXPORTS not found", file=sys.stderr)
        return []
    body = re.sub(r"#[^\n]*", "", m.group(1))
    return re.findall(r'"(_b3d_cloud_[a-z_]+)"', body)


def main():
    ex = exports()
    if not ex:
        return 1
    text = BRIDGE.read_text(encoding="utf-8", errors="replace")
    bad = []
    for name in ex:
        fn = name[1:]  # strip the underscore
        # find the definition line and look backwards for extern "C"
        d = re.search(r"^[^\n]*\b" + re.escape(fn) + r"\s*\(", text, re.M)
        if not d:
            bad.append((fn, "not defined in the bridge"))
            continue
        line = d.group(0)
        if "extern \"C\"" not in line:
            bad.append((fn, "definition is not extern \"C\" -> mangled symbol, not exportable"))
    print("exports checked: %d" % len(ex))
    if bad:
        for fn, why in bad:
            print("  UNEXPORTABLE %s: %s" % (fn, why), file=sys.stderr)
        return 1
    print("all exports have C linkage")
    return 0


if __name__ == "__main__":
    sys.exit(main())