# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 04:45 CST

## MILESTONE 11: the CI pipeline is real

`docker.yml` went green and its output is running on 211.

```
run 47691439920+ -> conclusion: success
  Set up job                 success
  checkout                   success
  Resolve the site bundle    success
  Compute lowercase image    success
  setup-buildx               success
  Log in to GHCR             success
  Build and push             success      <- published
  Smoke test the image       success
```

Pulled and run on 211:

```
docker pull ghcr.io/kumakaiha/b3d-studio-cloud:latest
  Digest: sha256:d5b5d52a6c8c870ec1c5c8f825f707f2e8bc7aa9961386a4820a69e0585f0153
  Status: Downloaded newer image            495 MB

docker ps
  b3d-cloud | ghcr.io/kumakaiha/b3d-studio-cloud:latest | Up
```

Probes against the CI image:

```
  healthz   200
  index     200 2762
  wasm      200 64009438
  bridge    200
  redir     301
  isolation: COOP same-origin / COEP require-corp / CORP cross-origin
  plugins: 5   agentd ok   gateway 200
```

Real browser against it:

```json
{"crossOriginIsolated":true,"hasSAB":true,"canvases":37,"title":"未命名",
 "handleStudio":true,"bridge":["function","function"],
 "version":"02.09.02.50","isLogin":false}
```

## Two CI bugs found and fixed (both real, both from logs)

| Bug | Message | Fix |
|---|---|---|
| duplicate YAML key | `failed to parse workflow: 'env' is already defined` | merged the two `env:` blocks |
| uppercase image tag | `invalid tag ...: repository name must be lowercase` | `${GITHUB_REPOSITORY,,}` into a step output |

The second one is worth noting: `github.repository` is `KUMAKAIHA/b3d-studio-cloud`,
and ghcr.io rejects uppercase. Silently worked locally, failed only in CI.

## What is now proven end to end

```
git push  ->  GitHub Actions  ->  ghcr.io image  ->  docker pull on 211
         ->  container up  ->  real browser: GUI + isolation + bridge + plugin
```

## Next
`wasm.yml` is running (full BambuStudio build, ~53 min). When it publishes
`site.tar.gz`, point the container at that Release instead of the mounted
`/opt/b3d/www`, which closes the last manual step.

## Blocked
none.

## Roadmap
1. [x] Official plugin + headless load
2. [x] fork/COW per-user isolation
3. [x] agentd + official init order
4. [x] GUI live in a real browser over HTTPS
5. [x] gateway + agentd services
6. [x] browser -> wss -> plugin
7. [x] login bridge injected
8. [x] Docker image built and verified
9. [x] **CI pipeline proven: push -> ghcr -> pull -> run -> browser**
10. [ ] wasm.yml completes and publishes the bundle
11. [ ] real Bambu ticket login
