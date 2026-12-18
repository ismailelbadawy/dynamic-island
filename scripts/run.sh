#!/usr/bin/env bash
# Build a debug app and launch it.
source "$(dirname "$0")/lib.sh"
"$ROOT_DIR/scripts/build.sh" debug
pkill -x "$APP_NAME" 2>/dev/null || true
open "$BUILD_DIR/debug/$APP_NAME.app"
