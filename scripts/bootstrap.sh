#!/usr/bin/env bash
# One-time setup for a fresh clone.
source "$(dirname "$0")/lib.sh"

require xcodebuild
require swift
require gh

log "Toolchain: $(swift --version 2>&1 | head -1)"
log "Resolving Swift packages"
swift package resolve

if [[ ! -f Config/release.local.env ]]; then
  cp Config/release.local.env.example Config/release.local.env
  log "Created Config/release.local.env: fill it in before releasing."
fi

log "Done. Next: scripts/build.sh, scripts/test.sh, scripts/run.sh"
