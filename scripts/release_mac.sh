#!/usr/bin/env bash
# Build, sign, notarize, and package a release on an Apple Silicon Mac.
# Requires valid Developer ID Application certificate and a notarytool keychain profile.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${CODESIGN_IDENTITY:?Set CODESIGN_IDENTITY to a Developer ID Application identity}"
: "${NOTARY_PROFILE:?Set NOTARY_PROFILE to an existing notarytool keychain profile}"
if [[ "$CODESIGN_IDENTITY" != Developer\ ID\ Application:* ]]; then
  echo "Developer ID Application identity required" >&2; exit 2
fi
LAB_MODE=0 UNIVERSAL="${UNIVERSAL:-1}" CODESIGN_IDENTITY="$CODESIGN_IDENTITY" ./scripts/build_app.sh
APP="build/DiscoBar.app"
ZIP="build/DiscoBar-notary-upload.zip"
rm -f "$ZIP"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"
xcrun notarytool submit "$ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$APP"
xcrun stapler validate "$APP"
spctl --assess --type exec -vv "$APP"
rm -f "$ZIP"
ditto -c -k --sequesterRsrc --keepParent "$APP" "build/DiscoBar-distribution.zip"
shasum -a 256 "build/DiscoBar-distribution.zip" > "build/DiscoBar-distribution.zip.sha256"
echo 'Distribution ZIP ready. Test on another clean Mac before publication.'
