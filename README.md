# b3d-studio-cloud

Private web BambuStudio on your own server, running the **official closed-source
network plugin** (`libbambu_networking.so`), so the app really talks to Bambu
Cloud — not a stub, not a reimplementation.

```
browser (BambuStudio compiled to wasm)
   │  wss  /cloud
nginx ─┴─ gateway ──unix── agentd (one forked child per session)
                              │
                              └── libbambu_networking.so ──► api.bambulab.cn
```

## What works today, measured

| Capability | Evidence |
|---|---|
| GUI runs in a browser, no streaming | real Chrome, 37 canvases, 中文 UI |
| **first-run wizard completes** | 6 clicks: 开始 → region → terms → printer → material → 结束 |
| **a project opens and a model loads** | STL written into MEMFS, `homepage_open_recentfile`, cube on the plate |
| **slicing works** | 152 layers, 1.22 m filament, 3.69 g, 10m37s, screenshot in `b3dshot/` |
| GUI driven without a human at the keyboard | `deploy/e2e-ui.mjs` runs clean end to end |
| official plugin loaded headless | `version 02.09.02.50` |
| plugin answers cloud calls | 10 commands, the plugin's own return values |
| per-user isolation | one process, one config dir, one plugin log per session |
| low memory | 64.4 MiB idle; a passive visitor costs nothing extra |
| app's own pages served | 13/13 (homepage, device, login, model …) |
| HTTPS + cross-origin isolation | `crossOriginIsolated: true` |
| CI → Docker image | push → ghcr → pull → run → browser verified |
| ticket callback → plugin | bad ticket rejected in 3.37 s, real round trip |

## What does not work, and why

**The in-app sign-in dialog cannot complete.** The webview port refuses to embed a
cross-origin page and opens it in a `noopener` tab; the cross-origin isolation that
makes the app's threads work is exactly what forbids the embed. See
[`docs/LOGIN-LIMIT.md`](docs/LOGIN-LIMIT.md).

Three workable alternatives, in order of practicality, are in
[`docs/HOW-TO-SIGN-IN.md`](docs/HOW-TO-SIGN-IN.md):

- **A (recommended)** reuse a config directory from a desktop BambuStudio sign-in —
  no browser on the server;
- **B** hand a ticket back through this server's own callback (implemented,
  redirect behaviour unverified);
- **C** paste a ticket.

## Deploy

```sh
docker run -d --name b3d-cloud --restart unless-stopped \
  -p 8140:8100 -p 8141:8101 \
  -v /opt/b3d/www:/opt/b3d/www \
  -v /opt/b3d/container-agents:/var/lib/b3d \
  -v /opt/b3d/tls:/etc/nginx/b3d-tls \
  -e B3D_HOST=192.168.100.211 \
  ghcr.io/kumakaiha/b3d-studio-cloud:latest
```

Or let the container fetch its own GUI from a Release and mount nothing for the site:

```sh
docker run ... -e B3D_SITE_URL=https://github.com/.../site.tar.gz ...
```

Details: [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md).

## First load is ~163 MB

The GUI is a wasm build with its resources preloaded, so the first visit downloads more
than a normal web app. Measured through the shipped nginx config:

| Asset | On the wire |
|---|---|
| `bambustudio.data` | 142.4 MB (387.6 MB uncompressed) |
| `bambustudio.wasm` | 20.3 MB (64.0 MB uncompressed) |
| `bambustudio.js` | 0.2 MB (1.1 MB uncompressed) |
| **total** | **~163 MB** (was 432 MB before gzip) |

Two things make that work, and both are easy to lose:

1. `gzip on` — it was explicitly `off`, which sent every byte raw;
2. `application/octet-stream` **and** `application/wasm` named in `gzip_types` — neither is
   in nginx's default list, so without them the two largest files stay uncompressed even
   with gzip enabled.

Everything after the first visit comes from the browser cache.

## Why one process per user

`bambu_network_create_agent()` is a **process-wide singleton** — three calls return
the same pointer. Threads therefore share one account; only a new process gets its
own. `fork()` after `dlopen` gives each session a private address space while the
64 MB of plugin text stays shared read-only.

Measured: parent 52.9 MB, each forked child +2.6 MB RSS; PSS shows ~7 MB of real
per-session memory. The user's Bambu account *is* the identity — there is no
server-side account system, no credential store, and no way for one visitor to see
another's printers.

## Documents

**Start here:** [STATE.md](STATE.md) for current status, then the two files below that
explain how to drive and how to verify. The rest are reference, grouped by the question
they answer. Files that record a superseded conclusion say so at the top.

| File | What it answers |
|---|---|
| [STATE.md](STATE.md) | current status and next action |
| [docs/DRIVING-THE-APP.md](docs/DRIVING-THE-APP.md) | how to script the UI: commands beat coordinates |
| [docs/VERIFICATION-LIMITS.md](docs/VERIFICATION-LIMITS.md) | what can and cannot be asserted automatically |

**Architecture**

| File | What it answers |
|---|---|
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | how the pieces fit |
| [docs/BRIDGE-CONTRACT.md](docs/BRIDGE-CONTRACT.md) | the wasm↔page contract, each point tied to a defect |
| [docs/CONNECTIONS.md](docs/CONNECTIONS.md) | one agentd fork per websocket, and why two can exist |
| [docs/PERSISTENCE.md](docs/PERSISTENCE.md) | what survives a reload and what does not |
| [docs/SESSION-DIRS.md](docs/SESSION-DIRS.md) | per-session directories and their reuse |
| [docs/TLS.md](docs/TLS.md) | why HTTPS is mandatory and what the cert costs |

**The cloud plugin**

| File | What it answers |
|---|---|
| [docs/DLSYM-INTERCEPT.md](docs/DLSYM-INTERCEPT.md) | how the plugin API is a lookup table behind `--wrap=dlsym` |
| [docs/SYMBOL-GAP.md](docs/SYMBOL-GAP.md) | 84 names the app misses vs 61 the stub owns |
| [docs/ACCEPTANCE-CRITERION.md](docs/ACCEPTANCE-CRITERION.md) | the target is 16 → 0, not 85 → 0 |
| [docs/PLUGIN-VERDICT.md](docs/PLUGIN-VERDICT.md) | reading the app's own compatibility statement |
| [docs/CAPABILITIES.md](docs/CAPABILITIES.md) | which cloud functions exist and which do not |

**Sign-in** (start at HOW-TO-SIGN-IN; the others record how the answer was reached)

| File | What it answers |
|---|---|
| [docs/HOW-TO-SIGN-IN.md](docs/HOW-TO-SIGN-IN.md) | current instructions |
| [docs/WHY-TICKET-CANNOT-REACH-APP.md](docs/WHY-TICKET-CANNOT-REACH-APP.md) | the listener is bound to an unreachable webview |
| [docs/LOGIN-CODE-PATH.md](docs/LOGIN-CODE-PATH.md) | the chain in the app's own code |
| [docs/MESSAGE-CHANNEL.md](docs/MESSAGE-CHANNEL.md) | `wx` exists only inside frames |

**History** — earlier conclusions, kept because the reasoning is still useful

| File | Note |
|---|---|
| [docs/DEFECTS.md](docs/DEFECTS.md) | every defect found, with how it was found |
| [docs/LOGIN-LIMIT.md](docs/LOGIN-LIMIT.md) | superseded by HOW-TO-SIGN-IN |
| [docs/LOGIN-PATH-B.md](docs/LOGIN-PATH-B.md) | superseded: argued for a route later measured closed |
| [docs/LOGIN.md](docs/LOGIN.md), [LOGIN-VIABILITY.md](docs/LOGIN-VIABILITY.md), [LOGIN-CORRECTION.md](docs/LOGIN-CORRECTION.md) | investigation records |

## Licence note

BambuStudio, the network plugin and its dependencies are Bambu Lab's; this repository
contains only build glue, a page-side bridge and the agent host. The plugin is
downloaded from Bambu's own public CDN at image build time.
