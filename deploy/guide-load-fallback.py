#!/usr/bin/env python3
"""Give the setup wizard a way to leave its loading page in a browser build.

guide/0/index.html is the "Loading . . ." frame the wizard opens first. Its load.js
waits for the host to send userguide_profile_load_finish through the wxWebView bridge,
then calls JumpToTarget() to open ../<target>/index.html.

In this build the GUI runs in a browser. There is no wxWebView bridge, so that message
never arrives and the frame stays on the loading screen - reported from a real browser
as an empty grey panel in the middle of the setup wizard.

Upstream already had a fallback and had commented it out:

    //setTimeout("JumpToTarget()",20*1000);

This restores it as a real timer, shortened to 1.5 s: waiting twenty seconds for a
message that can never be delivered is only a longer grey box.

Idempotent: running it twice is a no-op. Verifies by reading the file back.
"""
import sys, pathlib

MARK = "setTimeout(\"JumpToTarget()\",20*1000);"
FALLBACK = "\n".join([
    "// In the desktop app the host sends userguide_profile_load_finish through the",
    "// wxWebView bridge once the profile is ready, and this page waits for it. This",
    "// build runs the GUI in a browser, where that bridge does not exist, so the",
    "// message never arrives and the frame stays on the loading screen - the empty",
    "// grey panel in the middle of the setup wizard. Upstream had a fallback here and",
    "// commented it out; restored, and shortened, because waiting 20 s for a message",
    "// that cannot arrive is only a longer grey box.",
    "setTimeout(function () { if (TargetPage) JumpToTarget(); }, 1500);",
])

def patch(path):
    p = pathlib.Path(path)
    s = p.read_text(encoding="utf-8", errors="surrogateescape")
    if "setTimeout(function () { if (TargetPage) JumpToTarget(); }" in s:
        print("PASS  already patched :: %s" % path)
        return True
    if MARK not in s:
        print("FAIL  fallback marker not found in %s" % path, file=sys.stderr)
        print("      looked for: " + MARK, file=sys.stderr)
        return False
    p.write_text(s.replace(MARK, FALLBACK), encoding="utf-8", errors="surrogateescape")
    back = p.read_text(encoding="utf-8", errors="surrogateescape")
    if "JumpToTarget(); }, 1500" not in back:
        print("FAIL  write-verify failed for %s" % path, file=sys.stderr)
        return False
    print("PASS  fallback added :: %s" % path)
    return True

def main(argv):
    targets = [a for a in argv[1:] if not a.startswith("--")]
    if not targets:
        print("usage: guide-load-fallback.py <path to guide/0/load.js> [...]", file=sys.stderr)
        return 2
    ok = True
    for t in targets:
        ok = patch(t) and ok
    print()
    print("RESULT: " + ("ALL-PASS" if ok else "HAS-FAILURES"))
    return 0 if ok else 1

if __name__ == "__main__":
    sys.exit(main(sys.argv))
