#!/bin/bash
# Build agentd on the host. The official bambu_networking.hpp is vendored under
# third_party/ with the same include path BambuStudio uses, so no source patch needed.
set -e
cd "$(dirname "$0")"
mkdir -p third_party_root/slic3r/Utils
cp -f ../third_party/bambu_networking.hpp third_party_root/slic3r/Utils/bambu_networking.hpp
g++ -std=c++17 -O2 -Wall -Wextra -Wno-unused-parameter \
    -I src -I third_party_root \
    -o agentd src/agentd.cpp -ldl -lpthread
echo "BUILD-OK $(pwd)/agentd"
