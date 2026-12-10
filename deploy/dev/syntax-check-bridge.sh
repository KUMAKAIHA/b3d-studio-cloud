#!/bin/bash
# Local syntax check for the wasm bridge. Compiles nothing, links nothing, needs no emsdk.
#
# Why this exists: six build cycles were spent diagnosing a CI failure whose only visible output was
# an unrelated warning, because the diagnostic branch in the workflow was dead. The compiler itself was
# always able to answer directly - g++ with -fsyntax-only parses the same source and reports the same
# scope errors in about two seconds. Everything emscripten-specific that the file touches is a macro
# (MAIN_THREAD_EM_ASM, EMSCRIPTEN_KEEPALIVE, emscripten_log), so stubs are enough.
#
# Usage:  bash deploy/dev/syntax-check-bridge.sh [path-to-lan_printer_agent.cpp]
# Exit:   0 clean, 1 errors found, 2 setup problem
set -u

SRC=${1:-wasm-bridge/lan_printer_agent.cpp}
UP=${B3D_UPSTREAM_SRC:-/opt/bswasm-src/src}

[ -f "$SRC" ] || { echo "no source at $SRC" >&2; exit 2; }
[ -d "$UP" ] || { echo "no upstream tree at $UP (set B3D_UPSTREAM_SRC)" >&2; exit 2; }
[ -d "$UP/nlohmann" ] || { echo "upstream tree lacks nlohmann/ - wrong path?" >&2; exit 2; }

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/stub/emscripten"

# EM_ASM blocks contain JavaScript. A variadic macro that expands to a void cast swallows the braced
# block, because { ... } after an expression start is parsed as an initializer list and discarded.
cat > "$WORK/stub/emscripten.h" <<'EOF'
#pragma once
#include <cstdio>
#include <cstdint>
#define EMSCRIPTEN_KEEPALIVE
#define EM_LOG_CONSOLE 0
inline void emscripten_log(int, const char*, ...) {}
#define MAIN_THREAD_EM_ASM(...) ((void)0)
#define EM_ASM(...) ((void)0)
#define EM_ASM_INT(...) 0
#define MAIN_THREAD_EM_ASM_INT(...) 0
EOF
printf '#pragma once\n' > "$WORK/stub/emscripten/threading.h"
printf '#pragma once\n#ifndef SLIC3R_VERSION\n#define SLIC3R_VERSION "syntax-check"\n#endif\n' > "$WORK/stub/version.h"

g++ -std=gnu++17 -fsyntax-only -fno-exceptions \
    -include "$WORK/stub/version.h" \
    -I "$WORK/stub" -I "$UP" -I "$UP/slic3r/Utils" -I "$UP/slic3r" \
    "$SRC" > "$WORK/out.txt" 2>&1
rc=$?

# grep -c prints 0 and exits 1 when nothing matches, so appending || echo 0 would make the variable
# "0\n0", which compares unequal to "0" and reports errors that do not exist.
errs=$(grep -c ' error: ' "$WORK/out.txt" 2>/dev/null) || true
warns=$(grep -c ' warning: ' "$WORK/out.txt" 2>/dev/null) || true
errs=${errs:-0}
warns=${warns:-0}
echo "syntax-check: $SRC"
echo "  diagnostics: $errs error(s), $warns warning(s)"
if [ "$errs" != "0" ]; then
  echo "  --- errors ---"
  grep ' error: ' "$WORK/out.txt" | head -20
  exit 1
fi
if [ "$rc" != "0" ]; then
  echo "  --- non-zero exit without an 'error:' line ---"
  tail -20 "$WORK/out.txt"
  exit 1
fi
echo "  OK"
exit 0