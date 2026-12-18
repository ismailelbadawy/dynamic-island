#!/usr/bin/env bash
# Create (or show) the Sparkle EdDSA key pair. The private key lives in your
# login keychain; copy the printed public key into SU_PUBLIC_ED_KEY in Config/app.env.
source "$(dirname "$0")/lib.sh"
[[ -x "$SPARKLE_BIN/generate_keys" ]] || swift package resolve
"$SPARKLE_BIN/generate_keys"
