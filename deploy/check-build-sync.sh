#!/bin/bash
# Are the in-flight builds building the current source?
#
# Two artefacts, two pipelines, different inputs:
#   wasm bundle  <- wasm-bridge/ + .github/workflows/wasm.yml   (~50 min)
#   docker image <- agentd/ gateway/ deploy/ Dockerfile         (~1 min)
#
# Both have been started and then had their inputs changed underneath them. Check
# explicitly instead of finding out when the artefact misbehaves.
set -u
GH="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/gh_token"
REPO=KUMAKAIHA/b3d-studio-cloud
REPO_DIR="C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dcloud"

T=$(cat "$GH")
HEAD_SHA=$(git -C "$REPO_DIR" rev-parse HEAD)

echo "current HEAD: ${HEAD_SHA:0:12}"
echo

check() {
  local wf="$1" label="$2"; shift 2
  local run sha id st changed
  run=$(curl -s -H "Authorization: token $T" \
    "https://api.github.com/repos/$REPO/actions/workflows/$wf/runs?per_page=1")
  sha=$(echo "$run" | grep -m1 '"head_sha"' | sed 's/.*"\([a-f0-9]*\)".*/\1/')
  id=$(echo "$run" | grep -m1 '"id"' | grep -oE '[0-9]+')
  st=$(echo "$run" | grep -m1 '"status"' | sed 's/.*"\([a-z_]*\)".*/\1/')

  echo "== $label =="
  echo "   latest run: #$id  sha=${sha:0:12}  status=$st"

  if [ -z "$sha" ]; then echo "   no runs found"; echo; return; fi
  if [ "$sha" = "$HEAD_SHA" ]; then
    echo "   SYNC: building the current commit"; echo; return
  fi

  changed=$(git -C "$REPO_DIR" log --oneline "$sha..$HEAD_SHA" -- "$@" | head -8)
  if [ -z "$changed" ]; then
    echo "   SYNC: HEAD is ahead, but nothing in that range affects this artefact"
    echo; return
  fi

  echo "   STALE - these commits change its inputs:"
  echo "$changed" | sed "s/^/     /"
  echo "   re-trigger after they are final:"
  echo "     curl -X POST -H \"Authorization: token \$T\" \\"
  echo "       https://api.github.com/repos/$REPO/actions/runs/$id/cancel"
  echo "     curl -X POST -H \"Authorization: token \$T\" -H 'Accept: application/vnd.github+json' \\"
  echo "       https://api.github.com/repos/$REPO/actions/workflows/$wf/dispatches -d '{\"ref\":\"main\"}'"
  echo
}

# wasm.yml matters for two different reasons and they are not equal:
#   - the patch/overlay steps and the packaging step CHANGE THE ARTEFACT
#   - a tightened verification step does not
# Excluding it entirely would miss the first; including it flagged the second. So:
# check wasm-bridge/ strictly, and call out wasm.yml changes as "review, probably fine"
# instead of declaring the build stale.
check wasm.yml   "wasm bundle"  wasm-bridge/
NOTE=$(git -C "$REPO_DIR" log --oneline "$(curl -s -H "Authorization: token $T" \
  "https://api.github.com/repos/$REPO/actions/workflows/wasm.yml/runs?per_page=1" \
  | grep -m1 '"head_sha"' | sed 's/.*"\([a-f0-9]*\)".*/\1/')..$HEAD_SHA" \
  -- .github/workflows/wasm.yml 2>/dev/null | head -4)
if [ -n "$NOTE" ]; then
  echo "NOTE: wasm.yml changed since that build. If the change touches the overlay or"
  echo "      packaging steps the bundle differs; if it only tightens a check, it does not:"
  echo "$NOTE" | sed "s/^/        /"
  echo
fi
check docker.yml "docker image" agentd/ gateway/ deploy/b3d-login-bridge.js Dockerfile