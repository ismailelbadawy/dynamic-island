#!/usr/bin/env bash
# Store notarization credentials in the keychain under $NOTARY_KEYCHAIN_PROFILE.
# Prompts for Apple ID, Team ID and an app-specific password.
source "$(dirname "$0")/lib.sh"
[[ -n "${NOTARY_KEYCHAIN_PROFILE:-}" ]] || fail "Set NOTARY_KEYCHAIN_PROFILE in Config/release.local.env"
xcrun notarytool store-credentials "$NOTARY_KEYCHAIN_PROFILE"
