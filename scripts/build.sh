#!/usr/bin/env bash
# Build DynamicIsland.app.
#
#   scripts/build.sh [debug|release]
#
# debug   : host architecture, ad-hoc signed       -> build/debug/DynamicIsland.app
# release : universal (arm64 + x86_64), signed with
#           $SIGN_IDENTITY (default: ad-hoc "-")    -> build/release/DynamicIsland.app
source "$(dirname "$0")/lib.sh"

CONFIGURATION="${1:-debug}"
[[ "$CONFIGURATION" == "debug" || "$CONFIGURATION" == "release" ]] || fail "configuration must be debug or release"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"

ARCH_FLAGS=()
if [[ "$CONFIGURATION" == "release" ]]; then
  ARCH_FLAGS=(--arch arm64 --arch x86_64)
fi

log "Compiling ($CONFIGURATION) $APP_NAME $VERSION ($(build_number))"
swift build -c "$CONFIGURATION" ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"}
BIN_DIR="$(swift build -c "$CONFIGURATION" ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --show-bin-path)"

APP="$BUILD_DIR/$CONFIGURATION/$APP_NAME.app"
log "Assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Frameworks" "$APP/Contents/Resources"

cp "$BIN_DIR/$APP_NAME" "$APP/Contents/MacOS/$APP_NAME"
install_name_tool -add_rpath "@executable_path/../Frameworks" "$APP/Contents/MacOS/$APP_NAME" 2>/dev/null || true
# Drop absolute toolchain rpaths that point into the build machine's Xcode.
otool -l "$APP/Contents/MacOS/$APP_NAME" | awk '/LC_RPATH/{f=1} f&&/ path /{print $2; f=0}' | sort -u |
  grep '^/Applications/Xcode' | while read -r rpath; do
    install_name_tool -delete_rpath "$rpath" "$APP/Contents/MacOS/$APP_NAME"
  done

SPARKLE_FRAMEWORK="$BIN_DIR/Sparkle.framework"
if [[ ! -d "$SPARKLE_FRAMEWORK" ]]; then
  SPARKLE_FRAMEWORK="$(find "$ROOT_DIR/.build/artifacts" -path '*macos*/Sparkle.framework' -maxdepth 6 | head -1)"
fi
[[ -d "$SPARKLE_FRAMEWORK" ]] || fail "Sparkle.framework not found; run scripts/bootstrap.sh"
ditto "$SPARKLE_FRAMEWORK" "$APP/Contents/Frameworks/Sparkle.framework"

sed -e "s|__APP_NAME__|$APP_NAME|g" \
    -e "s|__BUNDLE_ID__|$BUNDLE_ID|g" \
    -e "s|__VERSION__|$VERSION|g" \
    -e "s|__BUILD_NUMBER__|$(build_number)|g" \
    -e "s|__MIN_MACOS__|$MIN_MACOS|g" \
    -e "s|__YEAR__|$(date +%Y)|g" \
    -e "s|__FEED_URL__|$FEED_URL|g" \
    -e "s|__SU_PUBLIC_ED_KEY__|$SU_PUBLIC_ED_KEY|g" \
    Resources/Info.plist > "$APP/Contents/Info.plist"
if [[ -z "$SU_PUBLIC_ED_KEY" ]]; then
  plutil -remove SUPublicEDKey "$APP/Contents/Info.plist"
fi
plutil -lint "$APP/Contents/Info.plist" >/dev/null

log "Signing with identity: $SIGN_IDENTITY"
SIGN_FLAGS=(--force --sign "$SIGN_IDENTITY")
if [[ "$SIGN_IDENTITY" != "-" ]]; then
  SIGN_FLAGS+=(--options runtime --timestamp)
fi
SPARKLE_VERSION_DIR="$APP/Contents/Frameworks/Sparkle.framework/Versions/B"
for nested in \
  "$SPARKLE_VERSION_DIR/XPCServices/Installer.xpc" \
  "$SPARKLE_VERSION_DIR/XPCServices/Downloader.xpc" \
  "$SPARKLE_VERSION_DIR/Autoupdate" \
  "$SPARKLE_VERSION_DIR/Updater.app" \
  "$APP/Contents/Frameworks/Sparkle.framework"; do
  if [[ "$nested" == *Downloader.xpc ]]; then
    codesign "${SIGN_FLAGS[@]}" --preserve-metadata=entitlements "$nested"
  else
    codesign "${SIGN_FLAGS[@]}" "$nested"
  fi
done
codesign "${SIGN_FLAGS[@]}" --entitlements Resources/DynamicIsland.entitlements "$APP"
codesign --verify --deep --strict "$APP"

log "Built $APP"
