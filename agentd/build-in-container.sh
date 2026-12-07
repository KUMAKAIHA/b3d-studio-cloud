#!/bin/sh
# Build agentd inside the container (same toolchain as the image).
set -e
exec g++ -std=c++17 -O2 -Wall -Wextra -Wno-unused-parameter \
    -DB3D_CLIENT_VERSION='"02.09.02.62"' \
    -I /opt/b3d/build/agentd/src \
    -I /opt/b3d/build/agentd/third_party_root \
    -o /usr/local/bin/b3d-agentd.next \
    /tmp/agentd-src.cpp -ldl -lpthread
