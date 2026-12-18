#!/usr/bin/env bash
# Cut a release from your Mac.
#
#   scripts/release.sh <MAJOR.MINOR.PATCH>
#
# 1. checks preconditions       5. builds a signed DMG, notarizes + staples it
# 2. runs lint and tests        6. generates the Sparkle appcast.xml
# 3. bumps VERSION and commits  7. tags vX.Y.Z, pushes, creates the GitHub release
# 4. builds, signs (Developer ID), notarizes and staples the app
source "$(dirname "$0")/lib.sh"

NEW_VERSION="${1:-}"
[[ "$NEW_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "usage: scripts/release.sh MAJOR.MINOR.PATCH"
TAG="v$NEW_VERSION"

# 1. Preconditions -----------------------------------------------------------
require gh
require hdiutil
[[ -n "${DEVELOPER_ID_APPLICATION:-}" ]] || fail "DEVELOPER_ID_APPLICATION missing in Config/release.local.env"
[[ -n "${NOTARY_KEYCHAIN_PROFILE:-}" ]] || fail "NOTARY_KEYCHAIN_PROFILE missing in Config/release.local.env"
[[ -n "${SU_PUBLIC_ED_KEY:-}" ]] || fail "SU_PUBLIC_ED_KEY empty in Config/app.env (run scripts/sparkle-keys.sh)"
[[ "$(git branch --show-current)" == "main" ]] || fail "releases are cut from main"
[[ -z "$(git status --porcelain)" ]] || fail "working tree is not clean"
git rev-parse "$TAG" >/dev/null 2>&1 && fail "tag $TAG already exists"
gh auth status >/dev/null 2>&1 || fail "gh is not authenticated"

# 2. Quality gate ------------------------------------------------------------
"$ROOT_DIR/scripts/lint.sh"
"$ROOT_DIR/scripts/test.sh"

# 3. Version bump ------------------------------------------------------------
log "Bumping version $VERSION -> $NEW_VERSION"
echo "$NEW_VERSION" > VERSION
git add VERSION
git commit -m "Release $TAG"
VERSION="$NEW_VERSION"

# 4. Build, sign, notarize app ----------------------------------------------
SIGN_IDENTITY="$DEVELOPER_ID_APPLICATION" "$ROOT_DIR/scripts/build.sh" release
APP="$BUILD_DIR/release/$APP_NAME.app"

notarize() {
  log "Notarizing $(basename "$1")"
  xcrun notarytool submit "$1" --keychain-profile "$NOTARY_KEYCHAIN_PROFILE" --wait
}

rm -rf "$DIST_DIR" && mkdir -p "$DIST_DIR"
APP_ZIP="$DIST_DIR/$APP_NAME-notarize.zip"
ditto -c -k --keepParent "$APP" "$APP_ZIP"
notarize "$APP_ZIP"
xcrun stapler staple "$APP"
rm "$APP_ZIP"

# 5. DMG ---------------------------------------------------------------------
DMG="$DIST_DIR/$APP_NAME-$NEW_VERSION.dmg"
STAGING="$(mktemp -d)"
ditto "$APP" "$STAGING/$APP_NAME.app"
ln -s /Applications "$STAGING/Applications"
log "Creating $DMG"
hdiutil create -volname "$APP_NAME" -srcfolder "$STAGING" -ov -format UDZO "$DMG"
rm -rf "$STAGING"
codesign --force --sign "$DEVELOPER_ID_APPLICATION" --timestamp "$DMG"
notarize "$DMG"
xcrun stapler staple "$DMG"
spctl --assess --type open --context context:primary-signature -v "$DMG"

# 6. Sparkle appcast ---------------------------------------------------------
# The feed lists the latest release only and is uploaded as a release asset,
# so FEED_URL (.../releases/latest/download/appcast.xml) always points at it.
log "Generating appcast"
APPCAST_DIR="$(mktemp -d)"
cp "$DMG" "$APPCAST_DIR/"
"$SPARKLE_BIN/generate_appcast" \
  --download-url-prefix "https://github.com/$GITHUB_REPO/releases/download/$TAG/" \
  -o "$DIST_DIR/appcast.xml" \
  "$APPCAST_DIR"
rm -rf "$APPCAST_DIR"

# 7. Publish -----------------------------------------------------------------
log "Tagging and publishing $TAG"
git tag -a "$TAG" -m "$APP_NAME $NEW_VERSION"
git push origin main "$TAG"
gh release create "$TAG" "$DMG" "$DIST_DIR/appcast.xml" \
  --repo "$GITHUB_REPO" \
  --title "$APP_NAME $NEW_VERSION" \
  --generate-notes

log "Released $TAG: https://github.com/$GITHUB_REPO/releases/tag/$TAG"
