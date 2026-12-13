# Where the plugin comes from, and why it cannot simply be swapped

Follow-up to `docs/printer-list-empty.md`. That document concluded the device list fails because the plugin
reports 02.09.02.50 while agentd is built for 02.09.02.62. This one tests whether the obvious fix - take the
plugin out of the matching official release - is possible. It is not, and the reason changes the plan.

## What the official Linux package contains

Downloaded `BambuStudio_ubu22-v02.09.02.62-...AppImage` (179 MB) and extracted it: 7660 files, 521 MB.

    bin/bambu-studio          128,232,064 bytes   version string 02.09.02.62
    bin/*.so                  ffmpeg libraries only (avcodec, swscale, ...)
    resources/cert            printer.cer, slicer_base64.cer

There is **no `libbambu_networking.so`** anywhere in it, and the main binary exports none of the
`bambu_network_*` entry points:

    nm -D squashfs-root/bin/bambu-studio | grep -c bambu_network_    -> 0

On Linux the networking layer is linked into the 122 MB executable. The desktop app does not load a plugin
at runtime the way this deployment does.

## What the deployed plugin actually is

    /opt/b3d/plugin/libbambu_networking.so   22,376,696 bytes   ELF64, DYN (shared object)
    dated Nov 11, same batch as libBambuSource.so, libagora_rtc_sdk.so, liblive555.so
    loaded by agentd: 8 mappings visible in /proc/<pid>/maps

So it is a real shared object that the process does load, but it is not something the official Linux
release ships. It carries its own set of companion libraries that a Linux AppImage does not contain.

## The obstacle that matters

The plugin's dynamic symbol table is empty:

    nm -D --defined-only libbambu_networking.so   -> 0 symbols
    nm -D libbambu_networking.so | wc -l          -> 0
    strings (216,082 entries)                      -> no readable version, no URL, no route

yet agentd resolves `bambu_network_query_bind_status` and the rest through `dlsym` and those calls succeed.
The exports are hidden in a way `nm` does not see, and the string table is scrambled. That is deliberate
protection on a closed-source component, not corruption.

Consequence: the version it reports (02.09.02.50) is the only external fact available about it. There is no
way from here to confirm which route it requests, and no Linux package to take a newer copy from.

## Options, with what each actually costs

1. **Find the plugin's real distribution channel.** The file predates this project (Nov 11) and arrived
   with its companion libraries. Whoever supplied it has a newer build. This is the only path that keeps
   the exclusion - the plugin is the one closed-source piece, and a newer copy means a newer API contract.

2. **Use the Windows or macOS package.** Both ship the networking module as a separate library. Its
   exports would need checking against the `dlsym` names agentd calls, and it is the wrong ELF/Mach-O
   format on Linux, so this only helps as a source of version information.

3. **Accept 02.09.02.50 and work around the missing route.** Not viable without knowing the route, and
   inventing one would break the 1:1 requirement.

## What was not done

No binary was replaced. The official package turned out not to contain the file, so there was nothing to
swap in; picking an arbitrary shared object from elsewhere would be exactly the guesswork this project has
avoided throughout.

Downloaded artefacts were removed afterwards; nothing in `/opt/b3d` was modified.