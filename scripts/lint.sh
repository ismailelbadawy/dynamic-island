#!/usr/bin/env bash
# Fail if any source violates the swift-format rules.
source "$(dirname "$0")/lib.sh"
swift format lint --strict --recursive --parallel Package.swift Sources Tests
log "Lint passed"
