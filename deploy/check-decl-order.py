#!/usr/bin/env python3
"""Fail if a file-scope symbol is used before it is defined.

Why this exists: our bridge had b3d_plate_result defined at line 505 and first called at 395, and
g_cb_waiters defined at 1400 and first used at 296. C++ rejects both. CI reported neither because the
workflow's failure branch was dead (bash -e killed it before the diagnostics). Six build cycles went
into theories about compiler silence; the compiler could have answered in two seconds.

This check needs no compiler and no slic3r headers, so it can run before the ninety-minute build.

Scope discipline: only column-0 definitions are considered. An earlier version scanned every line and
reported thirteen false positives, all of them function parameters and locals (cmd, payload, i, body)
matched against same-named globals further down. A gate that blocks clean code is worse than no gate.
"""
import re
import sys


def strip_noise(src):
    src = re.sub(r'/\*.*?\*/', lambda m: ' ' * len(m.group(0)), src, flags=re.S)
    src = re.sub(r'//[^\n]*', '', src)
    src = re.sub(r'"(?:[^"\\]|\\.)*"', lambda m: '"' + ' ' * (len(m.group(0)) - 2) + '"', src)
    src = re.sub(r"'(?:[^'\\]|\\.)*'", lambda m: "'" + ' ' * max(0, len(m.group(0)) - 2) + "'", src)
    return src


# A file-scope definition starts at column 0 and is followed by a body or an initialiser.
FUNC0 = re.compile(
    r'^(?:static\s+|inline\s+|extern\s+"C"\s+|EMSCRIPTEN_KEEPALIVE\s+)*'
    r'[A-Za-z_][\w:<>,\s&\*]*?\s([A-Za-z_][\w]*)\s*\([^;{]*\)\s*(?:const\s*)?\{',
    re.M,
)
VAR0 = re.compile(
    r'^(?:static\s+)?[A-Za-z_][\w:<>,\s&\*]*?\s([A-Za-z_][\w]*)\s*(?:\[[^\]]*\])?\s*=?\s*[;{]',
    re.M,
)

KEYWORDS = {'if', 'for', 'while', 'switch', 'return', 'sizeof', 'else', 'do', 'case', 'struct',
            'class', 'namespace', 'true', 'false', 'nullptr', 'using', 'typedef', 'template'}


def definitions(src):
    defs = {}
    for rx in (FUNC0, VAR0):
        for m in rx.finditer(src):
            name = m.group(1)
            if name in KEYWORDS or len(name) < 3:
                continue
            defs.setdefault(name, m.start())
    return defs


def main():
    if len(sys.argv) < 2:
        print('usage: check-decl-order.py <file.cpp>', file=sys.stderr)
        return 2
    src = strip_noise(open(sys.argv[1], encoding='utf-8', errors='replace').read())
    defs = definitions(src)
    if not defs:
        print('decl-order: no file-scope definitions found - parser out of date?', file=sys.stderr)
        return 1

    starts, off = [], 0
    for ln in src.split('\n'):
        starts.append(off)
        off += len(ln) + 1

    def line_of(pos):
        lo, hi = 0, len(starts) - 1
        while lo < hi:
            mid = (lo + hi + 1) // 2
            if starts[mid] <= pos:
                lo = mid
            else:
                hi = mid - 1
        return lo + 1

    # A use is an occurrence that is NOT part of a column-0 declaration line.
    problems = []
    for name, def_pos in defs.items():
        for m in re.finditer(r'\b' + re.escape(name) + r'\b', src):
            pos = m.start()
            if pos >= def_pos:
                continue
            # ignore the name where it appears inside a column-0 declaration of something else
            ls = starts[line_of(pos) - 1]
            if src[ls:ls + 1] and not src[ls].isspace():
                # column-0 line: it is a declaration, not a use
                continue
            problems.append((line_of(pos), name, line_of(def_pos)))
            break

    if problems:
        print('decl-order: %d symbol(s) used before definition' % len(problems), file=sys.stderr)
        for use_line, name, def_line in sorted(problems):
            print('  %s used at line %d, defined at line %d' % (name, use_line, def_line), file=sys.stderr)
        return 1
    print('  decl-order: %d file-scope symbols, all defined before use' % len(defs))
    return 0


if __name__ == '__main__':
    sys.exit(main())