#!/usr/bin/env bash
# Format sources in place with swift-format (config: .swift-format).
source "$(dirname "$0")/lib.sh"
swift format format --in-place --recursive --parallel Package.swift Sources Tests
log "Formatted"
