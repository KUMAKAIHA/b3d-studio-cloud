#!/bin/bash
# Put a minimal cube STL on the site so the app has something to slice.
# A 20mm cube, ASCII STL, 12 triangles - small enough to read, valid for the slicer.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
D=/opt/b3d/www/testmodel
mkdir -p "$D"
cat > "$D/cube20.stl" <<'STL'
solid cube
facet normal 0 0 -1
  outer loop
    vertex 0 0 0
    vertex 0 20 0
    vertex 20 20 0
  endloop
endfacet
facet normal 0 0 -1
  outer loop
    vertex 0 0 0
    vertex 20 20 0
    vertex 20 0 0
  endloop
endfacet
facet normal 0 0 1
  outer loop
    vertex 0 0 20
    vertex 20 20 20
    vertex 0 20 20
  endloop
endfacet
facet normal 0 0 1
  outer loop
    vertex 0 0 20
    vertex 20 0 20
    vertex 20 20 20
  endloop
endfacet
facet normal 0 -1 0
  outer loop
    vertex 0 0 0
    vertex 20 0 20
    vertex 20 0 0
  endloop
endfacet
facet normal 0 -1 0
  outer loop
    vertex 0 0 0
    vertex 0 0 20
    vertex 20 0 20
  endloop
endfacet
facet normal 1 0 0
  outer loop
    vertex 20 0 0
    vertex 20 0 20
    vertex 20 20 20
  endloop
endfacet
facet normal 1 0 0
  outer loop
    vertex 20 0 0
    vertex 20 20 20
    vertex 20 20 0
  endloop
endfacet
facet normal 0 1 0
  outer loop
    vertex 20 20 0
    vertex 20 20 20
    vertex 0 20 20
  endloop
endfacet
facet normal 0 1 0
  outer loop
    vertex 20 20 0
    vertex 0 20 20
    vertex 0 20 0
  endloop
endfacet
facet normal -1 0 0
  outer loop
    vertex 0 20 0
    vertex 0 20 20
    vertex 0 0 20
  endloop
endfacet
facet normal -1 0 0
  outer loop
    vertex 0 20 0
    vertex 0 0 20
    vertex 0 0 0
  endloop
endfacet
endsolid cube
STL
ls -la "$D/cube20.stl"
echo "=== reachable? ==="
curl -sk -o /dev/null -w "  /testmodel/cube20.stl %{http_code} %{size_download}\n" https://127.0.0.1:8140/testmodel/cube20.stl
REMOTE
