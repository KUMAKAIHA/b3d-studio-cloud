#!/bin/bash
set -e
cd "$(dirname "$0")"
g++ -std=c++17 -O2 -o smoke_test smoke_test.cpp -ldl -lpthread
echo "BUILD-OK"
