# Cleaning the test host: what was removed, what was kept, and one mistake

202 had accumulated a month of build and test residue. Started at 12 GB free (75% used), ended at 19 GB
free (60%), with the running service untouched throughout - healthz 200, live bundle md5 unchanged, 65
cloud symbols, one bundle copy left.

## Removed, each with the reason it was safe

| item | size | why |
|---|---|---|
| `www.old` | 706 MB | md5 identical to live - a rollback to it would change nothing |
| `www.failed` | 706 MB | artifact of the forced-failure rollback test |
| `/opt/b3d/verify/www` | 706 MB | Dec 7 copy, not mounted by any container |
| `/tmp/stage-wasm-*` | 706 MB | staged unpack from a manual test, deploy already consumed the real one |
| `/tmp/site-test.tar.gz` | 250 MB | the tarball uploaded for the pre-staged deploy test |
| `/root/.cache/pip` | 601 MB | package manager cache |
| CMake build dirs in `b3dwork` | 826 MB | 109 dirs, regenerable by cmake |
| `*.o` / `*.a` in `b3dwork` | 1.08 GB | 9387 objects, regenerable by the compiler |
| `bgui` build output | 1.3 GB | `bambustudio.wasm/.data/.js`, `build.ninja`, `CMakeCache.txt` - CI builds this now |

## Kept deliberately

| item | why |
|---|---|
| `/opt/b3dwork/bambu`, `owx`, `eng` | git trees with HEADs 23a3375 / 139e4f2a62 / adaee71 - the only source on 202 for an emergency rebuild |
| `/opt/b3dwork/bgui/gui-patched` | 17 files, the project's own GUI patches - not a build output |
| `/opt/emsdk6`, `/opt/bswasm-src` | the toolchain a rebuild needs |
| `/opt/printfarm-saas`, `/opt/lumina-studio` | other projects - not mine to remove |
| `/root/.cache/ms-playwright` | 1.2 GB, required for the browser acceptance |

## The mistake

`find -type d -name CMakeFiles -prune -exec rm -rf {} +` matched `src/build-utils/CMakeLists.txt`'s
parent directory name closely enough that two tracked source files went with it:

    src/build-utils/CMakeLists.txt
    src/build-utils/encoding-check.cpp

Caught by checking `git status` afterwards instead of assuming a cleanup touched only artifacts - the
deleted-count was 2, not 0. Both restored with `git checkout --`, verified back to 0 deletions in all three
git trees.

A cleanup command that pattern-matches directories will eventually match a directory whose name merely
resembles the pattern. The only reason this was recoverable is that the tree is under git and I looked.

## Left for a later decision

- `/opt/slicers.wasm`, `/opt/slicers-ci`, `/opt/bswasm`, `/opt/b3dcache`, `/opt/b3dsrc` (about 200 MB):
  Dec 6-7 slicer build attempts, superseded by the GitHub Actions pipeline, but not proven unreferenced.
- `/opt/b3dwork` is still 5.4 GB of source - shrinking further means deleting either source or toolchain,
  which turns a 202 rebuild into an impossible task.