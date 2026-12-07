# b3d — private web BambuStudio with the OFFICIAL cloud plugin.
#
# Two things run in this image:
#   agentd   native process that dlopens libbambu_networking.so (x86-64), forks
#            one child per session so each visitor has their own Bambu account
#   gateway  websocket door from the browser to agentd
# nginx serves the wasm bundle with the COOP/COEP headers that pthreads need.
#
# The wasm bundle (432 MB) is NOT built here: it is pulled from a Release asset
# so this image stays buildable in seconds and the 53-minute wasm build runs
# once, in its own workflow.
FROM debian:12-slim

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates curl nginx openssl nodejs g++ gcc libc6-dev make \
      unzip procps libstdc++6 libgcc-s1 \
    && rm -rf /var/lib/apt/lists/*

# ── native host for the closed-source plugin ────────────────────────────────
WORKDIR /opt/b3d/build
COPY agentd/ /opt/b3d/build/agentd/
COPY third_party/ /opt/b3d/build/third_party/
RUN cd /opt/b3d/build/agentd && bash build.sh \
    && install -Dm755 agentd  /usr/local/bin/b3d-agentd \
    && install -Dm755 agentctl /usr/local/bin/b3d-agentctl

# ── gateway (no npm deps on purpose) ────────────────────────────────────────
COPY gateway/gateway.mjs /opt/b3d/gateway.mjs
COPY gateway/login.mjs   /opt/b3d/login.mjs
COPY gateway/admin.mjs   /opt/b3d/admin.mjs
COPY deploy/admin-login.html /opt/b3d/admin-login.html
COPY deploy/admin-panel.html /opt/b3d/admin-panel.html
COPY deploy/admin-user.html  /opt/b3d/admin-user.html
COPY deploy/admin-panel.js   /opt/b3d/admin-panel.js
RUN node --check /opt/b3d/gateway.mjs && node --check /opt/b3d/login.mjs \
    && node --check /opt/b3d/admin.mjs && node --check /opt/b3d/admin-panel.js

# ── the official plugin + its cert, fetched at build time ───────────────────
# Public CDN, no auth: the same URL the slicer itself hits on a fresh install.
ARG PLUGIN_URL=https://public-cdn.bblmw.com/upgrade/studio/plugins/02.09.02.50/8c6a3bef27/linux_02.09.02.50.zip
RUN mkdir -p /opt/b3d/plugin /opt/b3d/plugin/resources/cert \
    && curl -fsSL "$PLUGIN_URL" -o /tmp/p.zip \
    && unzip -oq /tmp/p.zip -d /opt/b3d/plugin \
    && rm -f /tmp/p.zip \
    && ls -la /opt/b3d/plugin
COPY plugin-assets/cert/ /opt/b3d/plugin/resources/cert/

# ── the wasm site ───────────────────────────────────────────────────────────
# B3D_SITE_URL points at a Release asset with bambustudio.{html,js,wasm,data}.
ARG B3D_SITE_URL=""
RUN mkdir -p /opt/b3d/www && \
    if [ -n "$B3D_SITE_URL" ]; then \
      curl -fsSL "$B3D_SITE_URL" -o /tmp/site.tar.gz && \
      tar -xzf /tmp/site.tar.gz -C /opt/b3d/www && rm -f /tmp/site.tar.gz; \
    else echo "no B3D_SITE_URL: image has no GUI bundle, mount one at /opt/b3d/www"; fi
COPY deploy/b3d-login-bridge.js /opt/b3d/www/b3d-login-bridge.js
# Keep a pristine copy outside the VOLUME so a mounted site dir cannot serve a
# stale bridge; the entrypoint copies this over whatever was mounted.
COPY deploy/b3d-login-bridge.js /usr/local/share/b3d-login-bridge.js
COPY deploy/fix-site-refs.sh   /usr/local/bin/b3d-fix-site-refs.sh
RUN  chmod +x /usr/local/bin/b3d-fix-site-refs.sh

# ── a test model, so the app can be exercised without a user file ───────────
# This used to live only in the host mount /opt/b3d/www/testmodel, which meant the
# end-to-end test passed for as long as production was mounted and started returning
# 404 the moment the site came from a bundle instead. The model is 1.3 KB; shipping
# it in the image removes that hidden dependency.
COPY plugin-assets/testmodel/cube20.stl /usr/local/share/b3d-testmodel/cube20.stl
COPY deploy/fix-site-refs.sh   /usr/local/bin/b3d-fix-site-refs.sh
RUN  chmod +x /usr/local/bin/b3d-fix-site-refs.sh

# ── config ──────────────────────────────────────────────────────────────────
COPY deploy/nginx-docker.conf /etc/nginx/sites-available/b3d
COPY deploy/entrypoint.sh     /usr/local/bin/b3d-entrypoint
RUN rm -f /etc/nginx/sites-enabled/default \
    && ln -sf /etc/nginx/sites-available/b3d /etc/nginx/sites-enabled/b3d \
    && chmod +x /usr/local/bin/b3d-entrypoint

VOLUME ["/opt/b3d/www", "/var/lib/b3d", "/etc/nginx/b3d-tls"]
EXPOSE 8100 8101

HEALTHCHECK --interval=30s --timeout=5s --start-period=20s \
  CMD curl -sk -o /dev/null -w '%{http_code}' https://127.0.0.1:8100/healthz | grep -q 200 || exit 1

ENTRYPOINT ["/usr/local/bin/b3d-entrypoint"]
