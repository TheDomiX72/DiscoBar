#!/usr/bin/env bash
# Read-only local build by default. Explicit Developer ID required for release.
set -euo pipefail
cd "$(dirname "$0")/.."

DISCOBAR_RELEASE="${DISCOBAR_RELEASE:-0}"
if [[ "$DISCOBAR_RELEASE" != 0 && "$DISCOBAR_RELEASE" != 1 ]]; then
  echo "DISCOBAR_RELEASE must be 0 or 1" >&2; exit 2
fi
UNIVERSAL="${UNIVERSAL:-0}"
if [[ "$UNIVERSAL" != 0 && "$UNIVERSAL" != 1 ]]; then
  echo "UNIVERSAL must be 0 or 1" >&2; exit 2
fi
if [[ "$DISCOBAR_RELEASE" == 1 && -z "${CODESIGN_IDENTITY:-}" ]]; then
  echo "Release build requires CODESIGN_IDENTITY (Developer ID Application: ...)." >&2
  exit 2
fi

# Same app name, separate folders: neither build overwrites the other.
if [[ "$DISCOBAR_RELEASE" == 0 ]]; then
  KIND="default, read-only"
  OUT="build"
  SIGN="-"
  BUILD_FLAGS=(-Xswiftc -Osize)
else
  KIND="release"
  OUT="build/release"
  SIGN="$CODESIGN_IDENTITY"
  BUILD_FLAGS=(-Xswiftc -D -Xswiftc DISCOBAR_PRODUCTION)
fi
APP="$OUT/DiscoBar.app"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
printf 'DiscoBar %s (%s)\n' "$VERSION" "$KIND"

swift build -c release --arch arm64 --scratch-path "$OUT/.swift-arm64" -Xswiftc -Osize "${BUILD_FLAGS[@]}"
ARM_BIN="$(swift build -c release --arch arm64 --scratch-path "$OUT/.swift-arm64" --show-bin-path)/DiscoBar"
if [[ "$UNIVERSAL" == 1 ]]; then
  swift build -c release --arch x86_64 --scratch-path "$OUT/.swift-x86_64" -Xswiftc -Osize "${BUILD_FLAGS[@]}"
  INTEL_BIN="$(swift build -c release --arch x86_64 --scratch-path "$OUT/.swift-x86_64" --show-bin-path)/DiscoBar"
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
if [[ "$UNIVERSAL" == 1 ]]; then
  lipo -create "$ARM_BIN" "$INTEL_BIN" -output "$APP/Contents/MacOS/DiscoBar"
else
  cp "$ARM_BIN" "$APP/Contents/MacOS/DiscoBar"
fi
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp Resources/PrivacyInfo.xcprivacy "$APP/Contents/Resources/PrivacyInfo.xcprivacy"
printf 'APPL????' > "$APP/Contents/PkgInfo"
# Separate identifier: the two builds never share settings.
if [[ "$DISCOBAR_RELEASE" == 0 ]]; then
  /usr/libexec/PlistBuddy -c 'Set :CFBundleIdentifier io.github.thedomix72.discobar.readonly' "$APP/Contents/Info.plist"
fi
strip -x "$APP/Contents/MacOS/DiscoBar"
if [[ "$DISCOBAR_RELEASE" == 0 ]]; then
  codesign --force --sign "$SIGN" --options runtime "$APP"
else
  codesign --force --sign "$SIGN" --timestamp --options runtime "$APP"
fi
codesign --verify --strict --verbose=2 "$APP"
lipo -archs "$APP/Contents/MacOS/DiscoBar"
touch "$APP"
echo "OK -> $APP (v$VERSION)"
