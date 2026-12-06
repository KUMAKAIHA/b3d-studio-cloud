# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 16:40 CST

## MILESTONE 51: the repo is now usable by someone who is not me

Two things were missing for that: an entry point that tells the truth, and a
one-file deployment.

### README rewritten

The old one predated almost every finding. It now leads with a table of what works
**with the evidence for each line**, then states plainly what cannot work (the
in-app login dialog) and links to the three alternatives. Someone reading it knows
within a screen what they are getting.

### docker-compose.yml, validated on the target

```sh
docker compose -f docker-compose.yml config -q   ->  rc=0   (on 211)
```

Three volumes, each with a comment saying what it is for:

| Volume | Holds |
|---|---|
| `./site` | the GUI bundle (anonymous volume when `B3D_SITE_URL` is set) |
| `./agents` | per-session plugin state — the only place credentials live |
| `./tls` | TLS material, generated if absent |

Healthcheck included, so `docker compose up -d` gives a container that reports
healthy rather than one you have to poke.

## Documentation index

| File | Answers |
|---|---|
| README.md | what this is, what works, how to deploy |
| ARCHITECTURE.md | how the pieces fit |
| BRIDGE-CONTRACT.md | the wasm↔page contract, 8 points each tied to a defect |
| LOGIN-LIMIT.md | why the in-app dialog cannot work |
| HOW-TO-SIGN-IN.md | three paths with tradeoffs |
| TLS.md | why HTTPS is mandatory, cert options |
| STATE.md | status and next action |

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done — 4/4 endpoints, 13/13 app pages |
| official source transpiled | done |
| official closed plugin (server) | done — 10 commands |
| multi-account isolation | done — per process/dir/log |
| low memory | done — passive visitor 0, active ~7 MB, idles back |
| CI -> Docker image | done |
| mount-free delivery | done |
| login | documented, 3 paths, A recommended |
| GUI drives the cloud path | waiting — run 47701277429 |

## Build

```
47701277429 @ bf1de89   Build running (~7 min in)
```

## Next
Release -> `switch-to-release.sh` -> `hasB3DCloud` flips to `"function"`.

## Blocked
Human sign-in.
