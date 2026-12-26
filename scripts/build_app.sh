#!/usr/bin/env bash
# Secure local LAB build by default. Explicit Developer ID required for release.
set -euo pipefail
cd "$(dirname "$0")/.."

LAB_MODE="${LAB_MODE:-1}"
if [[ "$LAB_MODE" != 0 && "$LAB_MODE" != 1 ]]; then
  echo "LAB_MODE must be 0 or 1" >&2; exit 2
fi
UNIVERSAL="${UNIVERSAL:-0}"
if [[ "$UNIVERSAL" != 0 && "$UNIVERSAL" != 1 ]]; then
  echo "UNIVERSAL must be 0 or 1" >&2; exit 2
fi
if [[ "$LAB_MODE" == 0 && -z "${CODESIGN_IDENTITY:-}" ]]; then
  echo "Release build requires CODESIGN_IDENTITY (Developer ID Application: ...)." >&2
  exit 2
fi

if [[ "$LAB_MODE" == 1 ]]; then
  APP="build/DiscoBar-LAB.app"
  SIGN="-"
  BUILD_FLAGS=(-Xswiftc -Osize)
else
  APP="build/DiscoBar.app"
  SIGN="$CODESIGN_IDENTITY"
  BUILD_FLAGS=(-Xswiftc -D -Xswiftc DISCOBAR_PRODUCTION)
fi
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
printf 'DiscoBar %s (LAB_MODE=%s)\n' "$VERSION" "$LAB_MODE"

swift build -c release --arch arm64 --scratch-path build/.swift-arm64 -Xswiftc -Osize "${BUILD_FLAGS[@]}"
ARM_BIN="$(swift build -c release --arch arm64 --scratch-path build/.swift-arm64 --show-bin-path)/DiscoBar"
if [[ "$UNIVERSAL" == 1 ]]; then
  swift build -c release --arch x86_64 --scratch-path build/.swift-x86_64 -Xswiftc -Osize "${BUILD_FLAGS[@]}"
  INTEL_BIN="$(swift build -c release --arch x86_64 --scratch-path build/.swift-x86_64 --show-bin-path)/DiscoBar"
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
if [[ "$LAB_MODE" == 1 ]]; then
  /usr/libexec/PlistBuddy -c 'Set :CFBundleIdentifier io.github.thedomix72.discobar.lab' "$APP/Contents/Info.plist"
  /usr/libexec/PlistBuddy -c 'Set :CFBundleName DiscoBar LAB' "$APP/Contents/Info.plist"
  /usr/libexec/PlistBuddy -c 'Set :CFBundleDisplayName DiscoBar LAB' "$APP/Contents/Info.plist"
fi
strip -x "$APP/Contents/MacOS/DiscoBar"
if [[ "$LAB_MODE" == 1 ]]; then
  codesign --force --sign "$SIGN" --options runtime "$APP"
else
  codesign --force --sign "$SIGN" --timestamp --options runtime "$APP"
fi
codesign --verify --strict --verbose=2 "$APP"
lipo -archs "$APP/Contents/MacOS/DiscoBar"
touch "$APP"
echo "OK -> $APP (v$VERSION)"
