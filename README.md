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
| official plugin loaded headless | `version 02.09.02.50` |
| plugin answers cloud calls | 10 commands, the plugin's own return values |
| per-user isolation | one process, one config dir, one plugin log per session |
| low memory | ~7 MB PSS per active session; a passive visitor costs 0 |
| app's own pages served | 13/13 (homepage, device, login, model …) |
| HTTPS + cross-origin isolation | `crossOriginIsolated: true` |
| CI → Docker image | push → ghcr → pull → run → browser verified |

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

| File | What it answers |
|---|---|
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | how the pieces fit |
| [docs/BRIDGE-CONTRACT.md](docs/BRIDGE-CONTRACT.md) | the wasm↔page contract, each point tied to a defect |
| [docs/LOGIN-LIMIT.md](docs/LOGIN-LIMIT.md) | why the in-app login dialog cannot work |
| [docs/HOW-TO-SIGN-IN.md](docs/HOW-TO-SIGN-IN.md) | three paths, with the tradeoffs |
| [docs/TLS.md](docs/TLS.md) | why HTTPS is mandatory and what the cert costs |
| [STATE.md](STATE.md) | current status and next action |

## Licence note

BambuStudio, the network plugin and its dependencies are Bambu Lab's; this repository
contains only build glue, a page-side bridge and the agent host. The plugin is
downloaded from Bambu's own public CDN at image build time.
