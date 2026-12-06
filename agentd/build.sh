#!/bin/bash
# Build agentd. Vendored headers (no network, no BambuStudio tree needed):
#   ../third_party/bambu_networking.hpp  GPL, from BambuStudio src/slic3r/Utils/
#   ../third_party/nlohmann/             MIT, header-only JSON
set -e
cd "$(dirname "$0")"
rm -rf third_party_root
mkdir -p third_party_root/slic3r/Utils
cp -f ../third_party/bambu_networking.hpp third_party_root/slic3r/Utils/bambu_networking.hpp
cp -rf ../third_party/nlohmann third_party_root/nlohmann
# Must match the studio build that produced the plugin, or the server rejects us.
VER="${B3D_CLIENT_VERSION:-02.09.02.62}"
g++ -std=c++17 -O2 -Wall -Wextra -Wno-unused-parameter \
    -DB3D_CLIENT_VERSION="\"$VER\"" \
    -I src -I third_party_root \
    -o agentd src/agentd.cpp -ldl -lpthread
gcc -O1 -o agentctl src/agentctl.c
echo "BUILD-OK $(pwd)/agentd $(pwd)/agentctl (client-version=$VER)"
