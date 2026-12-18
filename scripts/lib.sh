#!/usr/bin/env bash
# Shared helpers. Source from other scripts; do not run directly.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

# shellcheck source=../Config/app.env
source "$ROOT_DIR/Config/app.env"
if [[ -f "$ROOT_DIR/Config/release.local.env" ]]; then
  # shellcheck disable=SC1091
  source "$ROOT_DIR/Config/release.local.env"
fi

VERSION="$(tr -d '[:space:]' < "$ROOT_DIR/VERSION")"
BUILD_DIR="$ROOT_DIR/build"
DIST_DIR="$ROOT_DIR/dist"
SPARKLE_BIN="$ROOT_DIR/.build/artifacts/sparkle/Sparkle/bin"

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
fail() { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

require() {
  command -v "$1" >/dev/null 2>&1 || fail "'$1' is required but not installed."
}

build_number() {
  git -C "$ROOT_DIR" rev-list --count HEAD 2>/dev/null || echo 0
}
