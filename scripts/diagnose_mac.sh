#!/usr/bin/env bash
# READ ONLY: collect signing and Gatekeeper diagnostics on the test Mac.
# Does not alter quarantine, trust, permissions or system settings.
set -u
APP="${1:-/Applications/DiscoBar.app}"
echo '=== COMPUTER ==='
sw_vers 2>&1 || true
uname -m
echo
printf 'APP = %s\n' "$APP"
if [[ ! -d "$APP" ]]; then echo 'APP not found: pass the full .app path as first argument'; exit 1; fi
PLIST="$APP/Contents/Info.plist"
for KEY in CFBundleIdentifier CFBundleShortVersionString LSMinimumSystemVersion; do
  /usr/libexec/PlistBuddy -c "Print :$KEY" "$PLIST" 2>&1 || true
done
echo
printf '%s\n' '=== ARCHITECTURES ==='
lipo -archs "$APP/Contents/MacOS/DiscoBar" 2>&1 || true
echo
printf '%s\n' '=== CODE SIGNATURE ==='
codesign --verify --strict --verbose=2 "$APP" 2>&1 || true
codesign -dv --verbose=3 "$APP" 2>&1 || true
echo
printf '%s\n' '=== GATEKEEPER ==='
spctl --assess --type exec -vv "$APP" 2>&1 || true
echo
printf '%s\n' '=== NOTARIZATION TICKET ==='
xcrun stapler validate "$APP" 2>&1 || true
echo
printf '%s\n' '=== DOWNLOAD QUARANTINE (read-only) ==='
xattr -p com.apple.quarantine "$APP" 2>&1 || true
echo
printf '%s\n' '=== FINISHED: no system settings modified ==='
