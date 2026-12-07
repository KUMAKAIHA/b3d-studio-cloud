#!/bin/sh
set -e
mkdir -p /src
cd /src
g++ -std=c++17 -O2 -Wall -Wextra -Wno-unused-parameter \
    -DB3D_CLIENT_VERSION='"02.09.02.62"' \
    -I /opt/b3d/build/agentd/src \
    -I /opt/b3d/build/agentd/third_party_root \
    -o /out/b3d-agentd-new /src/agentd.cpp -ldl -lpthread
echo BUILD-OK
