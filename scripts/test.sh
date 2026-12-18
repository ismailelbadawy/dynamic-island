#!/usr/bin/env bash
# Run all unit tests (Swift Testing).
source "$(dirname "$0")/lib.sh"
log "Running tests"
swift test "$@"
