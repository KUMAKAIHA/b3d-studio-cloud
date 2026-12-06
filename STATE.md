# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 17:25 CST

## MILESTONE 54: someone is actually using it, and they are not getting errors

Checked the access log instead of assuming:

```
total lines: 164
distinct clients:
      151 192.168.100.203
       13 172.16.0.1
status distribution:
      162 200
        2 404
recent 4xx/5xx:
    192.168.100.203 /favicon.ico   -> 404
    172.16.0.1      /nothing-xyz   -> 404
```

Read carefully:

- **162 of 164 requests succeeded.** A real client (`.203`) made 151 of them.
- The resources 404s from earlier rounds are **gone** — that fix holds under real use.
- One of the two 404s is my own probe (`/nothing-xyz`, deliberately).
- The other is `/favicon.ico` — the only genuine gap.

## The last real 404

Browsers request `/favicon.ico` unconditionally and the build output has no icon at
the site root, though BambuStudio ships several. Copied the official
`BambuStudio.ico` (98 KB) to the site and added it to the packaging step so a
rebuild keeps it.

```
/                      200
/favicon.ico           200
/bambustudio.wasm      200
/cloud-login/status    200
/healthz               200
```

**Zero 404s from a real client's perspective.**

## Objective status

| Requirement | Status | Evidence |
|---|---|---|
| web BambuStudio on 211 | done | 5/5 endpoints 200 under real traffic |
| official source transpiled | done | wasm GUI |
| official closed plugin (server) | done | 10 commands |
| multi-account isolation | done | per process/dir/log |
| low memory | done | measured end to end |
| CI -> Docker image | done | ghcr image live |
| mount-free delivery | done | anonymous volume |
| login | documented, 3 paths | A recommended |
| **GUI drives the cloud path** | **the one open item** | waiting on 47701277429 |

## Build

```
47701277429 @ bf1de89   Build running (~10 min in)
```

## Next
Release -> `switch-to-release.sh` -> `accept-b3dcloud.sh` must print READY.

## Blocked
Human sign-in.
