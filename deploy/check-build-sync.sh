#!/bin/bash
# Is the running wasm build actually building the current source?
#
# Three times now a long build was started and then the wasm sources changed under
# it, so the artefact would have carried known defects. A 50-minute build is too
# expensive to discover that at the end, so check it explicitly.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
GH="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/gh_token"
REPO=KUMAKAIHA/b3d-studio-cloud

T=$(cat "$GH")
HEAD_SHA=$(git -C "C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dcloud" rev-parse HEAD)

echo "current HEAD: ${HEAD_SHA:0:12}"

RUN=$(curl -s -H "Authorization: token $T" \
  "https://api.github.com/repos/$REPO/actions/workflows/wasm.yml/runs?per_page=1")
RUN_SHA=$(echo "$RUN" | grep -m1 '"head_sha"' | sed 's/.*"\([a-f0-9]*\)".*/\1/')
RUN_ID=$(echo "$RUN" | grep -m1 '"id"' | grep -oE '[0-9]+')
RUN_ST=$(echo "$RUN" | grep -m1 '"status"' | sed 's/.*"\([a-z_]*\)".*/\1/')

echo "latest wasm run: #$RUN_ID  sha=${RUN_SHA:0:12}  status=$RUN_ST"

if [ "$RUN_SHA" = "$HEAD_SHA" ]; then
  echo "SYNC: the build is on the current commit"
  exit 0
fi

echo "HEAD is ahead of the build; checking whether it matters:"
# Only paths that actually end up inside the bundle count. deploy/ holds scripts
    # that run on the host, so touching them does not invalidate a build - including
    # it here made this check cry wolf the moment the check itself was committed.
    # The bundle is built from wasm-bridge/ (stub + page bridge) and the packaging
    # step in .github/workflows/wasm.yml.
    CHANGED=$(git -C "C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dcloud" \
      log --oneline "$RUN_SHA..$HEAD_SHA" -- wasm-bridge/ .github/workflows/wasm.yml | head -12)
    if [ -z "$CHANGED" ]; then
      echo "SYNC: the build predates $RUN_SHA..$HEAD_SHA but nothing in that range"
      echo "      affects the bundle (no wasm-bridge/ or wasm.yml changes)."
      exit 0
    fi
    echo "$CHANGED"

echo
echo "The commits above change code that goes into the wasm bundle, so this"
echo "artefact will carry the defects they fix. Cancel and re-trigger:"
echo "  curl -X POST -H 'Authorization: token $T' \\"
echo "    https://api.github.com/repos/$REPO/actions/runs/$RUN_ID/cancel"
echo "  curl -X POST -H 'Authorization: token $T' -H 'Accept: application/vnd.github+json' \\"
echo "    https://api.github.com/repos/$REPO/actions/workflows/wasm.yml/dispatches -d '{\"ref\":\"main\"}'"
exit 3
