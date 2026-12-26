#!/usr/bin/env bash
# Safe static syntax and pure logic tests; no mounted volumes touched.
set -euo pipefail
cd "$(dirname "$0")/.."
command -v swiftc >/dev/null
# "bash -n a b c" parses only the first file: check every script on its own.
for script in scripts/*.sh; do
  bash -n "$script"
done
swiftc -frontend -parse Sources/DiscoBar/*.swift
# Default and release builds run the same code: no feature may depend on the build.
if grep -rnE '^[[:space:]]*#(if|elseif)|DISCOBAR_PRODUCTION' Sources scripts --include='*.swift' --include='*.sh' | grep -v '^scripts/test_static.sh:'; then
  echo 'Code must not change with the build' >&2
  exit 1
fi
# Launch at login and the notification permission are each requested in one place, and only after a click.
login_calls="$(grep -rnE '(mainApp|loginItem\(.*\)|agent\(.*\)|daemon\(.*\))\.(un)?register\(' Sources --include='*.swift' || true)"
if [[ "$(grep -c . <<<"$login_calls")" -ne 2 ]] || grep -vq '^Sources/DiscoBar/LoginItem+System.swift:' <<<"$login_calls" ||
   [[ "$(grep -rnF 'LoginItem.register()' Sources --include='*.swift' | grep -c .)" -ne 1 ]] ||
   ! grep -A 12 -F '@objc private func toggleLogin(' Sources/DiscoBar/MenuController.swift | grep -Fq 'try LoginItem.register()'; then
  printf 'Launch at login may change only in LoginItem+System.swift, from a click:\n%s\n' "$login_calls" >&2
  exit 1
fi
if [[ "$(grep -rnF 'requestAuthorization(' Sources --include='*.swift' | grep -c .)" -ne 1 ]]; then
  echo 'The notification permission must be requested in one place' >&2
  exit 1
fi
# Exactly one place in the app can unmount or eject, and it must go through Ejector.
unmount_calls="$(grep -rnE '(unmountVolume|unmountAndEjectDevice|DADisk(Unmount|Eject)|[^a-zA-Z.]unmount\(2\))' Sources --include='*.swift' || true)"
if [[ "$(grep -c . <<<"$unmount_calls")" -ne 1 ]] ||
   ! grep -Fq 'Sources/DiscoBar/Ejector+System.swift' <<<"$unmount_calls"; then
  printf 'Only Ejector+System.swift may unmount, once:\n%s\n' "$unmount_calls" >&2
  exit 1
fi
# Never forced: no force options, and no diskutil/umount verbs that change a disk.
if grep -rnE 'kDADiskUnmountOptionForce|MNT_FORCE|unmountDisk|"(eject|unmount|umount|force|mountDisk|mount)"|/sbin/u?mount' \
     Sources scripts --include='*.swift' --include='*.sh' | grep -v '^scripts/test_static.sh:'; then
  echo 'Forced or command-line unmounts are not allowed' >&2
  exit 1
fi
# A permission can only come from EjectionPolicy, computed from fresh readings: no fixed certification values.
grep -Fq 'fileprivate init(target: VolumeIdentity' Sources/DiscoBar/EjectionPolicy.swift
grep -Fq 'UnmountAuthorizationPolicy.permitsUnmount(' Sources/DiscoBar/EjectionPolicy.swift
grep -Fq 'PhysicalEjectionPolicy.permitsWholeDiskEject(' Sources/DiscoBar/EjectionPolicy.swift
if grep -rnE '(certified|Certified|identityVerified|[iI]nventoryVerified|inventoryIsComplete|isEjectable)(: Bool)? *[:=] *true|isProtected(: Bool)? *[:=] *false' \
     Sources --include='*.swift'; then
  echo 'Safety values that allow an ejection must be computed, not fixed' >&2
  exit 1
fi
# The plan is checked again right before acting.
grep -Fq 'guard fresh == plan, EjectionPolicy.isCurrent(plan, probe: probe)' Sources/DiscoBar/Ejector.swift
# The topology collector is diagnostics-only; no permission is derived from it.
grep -Fq 'NON certifica tutte le partizioni' Sources/DiscoBar/APFSContainerTopologyPolicy.swift
grep -Fq 'Nessuna espulsione autorizzata.' scripts/apfs_topology_main.swift
# Never infer a whole-disk safe state from a single no-role APFS container.
grep -Fq 'static func protectedWholeDiskIDs' Sources/DiscoBar/APFSContainerTopologyPolicy.swift
grep -Fq 'APFSContainerTopologyPolicy.protectedWholeDiskIDs(in: links)' scripts/apfs_topology_main.swift
grep -Fq 'nessun ruolo APFS Backup/Sidecar riportato ADESSO' scripts/apfs_topology_main.swift
grep -Fq 'Root ID non correlati' scripts/apfs_topology_main.swift
# Prevent reintroducing unnecessary AppKit redraws when scans are unchanged.
grep -Fq 'guard changed else {' Sources/DiscoBar/MenuController.swift
# Single-menu resource footer: sampling only while menu is open.
grep -Fq 'ResourceFooterView(frame: .zero)' Sources/DiscoBar/MenuController.swift
# Resource footer must match the native menu headings (11pt) and row values (13pt).
grep -Fq 'heading.font = .systemFont(ofSize: 11, weight: .semibold)' Sources/DiscoBar/ResourceFooter.swift
grep -Fq 'label.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)' Sources/DiscoBar/ResourceFooter.swift
grep -Fq 'cpuLabel.alignment = .left' Sources/DiscoBar/ResourceFooter.swift
grep -Fq 'memoryLabel.alignment = .center' Sources/DiscoBar/ResourceFooter.swift
grep -Fq 'uptimeLabel.alignment = .right' Sources/DiscoBar/ResourceFooter.swift
# Final menu position is reserved for Quit, AFTER the noninteractive resource footer.
footer_line="$(grep -nF 'menu.addItem(item)' Sources/DiscoBar/MenuController.swift | head -1 | cut -d: -f1)"
quit_line="$(grep -nF 'menu.addItem(quit)' Sources/DiscoBar/MenuController.swift | head -1 | cut -d: -f1)"
if [[ -z "$footer_line" || -z "$quit_line" || "$quit_line" -le "$footer_line" ]]; then
  echo 'Quit must be placed after the resource footer' >&2
  exit 1
fi
grep -Fq 'resourceMonitor.start(view: footer)' Sources/DiscoBar/MenuController.swift
grep -Fq 'resourceMonitor.stop()' Sources/DiscoBar/MenuController.swift
grep -Fq 'timer?.invalidate()' Sources/DiscoBar/ResourceFooter.swift
grep -Fq 'RunLoop.main.add(t, forMode: .common)' Sources/DiscoBar/ResourceFooter.swift
if grep -E 'diskutil|unmountVolume|tmutil' Sources/DiscoBar/ResourceFooter.swift; then
  echo 'Resource footer must not access disks or Time Machine' >&2
  exit 1
fi
if [[ -e Sources/DiscoBar/ResourceMonitorWindow.swift ]] ||
   grep -Fq 'showResourceMonitor' Sources/DiscoBar/MenuController.swift; then
  echo 'Separate resource window must not be present in the single-menu app' >&2
  exit 1
fi
# The default build keeps its own identifier and folder.
grep -Fq 'DISCOBAR_RELEASE="${DISCOBAR_RELEASE:-0}"' scripts/build_app.sh
grep -Fq 'Set :CFBundleIdentifier io.github.thedomix72.discobar.readonly' scripts/build_app.sh
grep -Fq 'OUT="build/release"' scripts/build_app.sh
# DiscoBar never uses the network. Its only web address opens in the browser, after a click in the About window.
about=Sources/DiscoBar/AboutWindow.swift
count() { grep -rhoE "$1" Sources --include='*.swift' | grep -c . || true; }
if [[ "$(count '[hH][tT][tT][pP][sS]?:|\b([fF][tT][pP]|[wW][sS][sS]?):|[wW]{3}\.')" -ne 1 ]] ||
   ! grep -Fxq '    private static let beerPage = URL(string: "https://buymeacoffee.com/thedomix72")!' "$about"; then
  echo 'The beer page must be the only web address in the app, without parameters' >&2
  exit 1
fi
if [[ "$(count 'openBeerPage')" -ne 2 || "$(count 'beerPage')" -ne 3 ]] ||
   grep -rnE 'performClick|sendAction\(' Sources --include='*.swift' | grep -vF 'VersionHistoryWindow.swift:' ||
   ! grep -Fxq '        @objc func openBeerPage() { NSWorkspace.shared.open(beerPage) }' "$about" ||
   ! grep -Fq 'action: #selector(Actions.openBeerPage))' "$about"; then
  echo 'The beer page may be opened only by a click on its line' >&2
  exit 1
fi
# The About window opens only from the menu, and no other part of the app asks for a beer.
if [[ "$(count 'AboutWindow\.show')" -ne 1 || "$(count 'showAbout')" -ne 2 ]] ||
   ! grep -Fq '@objc private func showAbout(' Sources/DiscoBar/MenuController.swift ||
   grep -rniE 'birra|beer|🍺|donat|donaz|coffee' Sources --include='*.swift' | grep -vE '^Sources/DiscoBar/(AboutWindow|VersionHistory)\.swift:'; then
  echo 'The invitation belongs in the About window only' >&2
  exit 1
fi
if grep -rnE 'URLSession|URLRequest|URLComponents|URLProtocol|NSURLConnection|NSURLDownload|CFNetwork|CFHTTP|CFSocket|CFHost|CF(Read|Write)?Stream|(Input|Output)Stream|getStreamsToHost|NetService|NW(Connection|Listener|Browser|PathMonitor|Endpoint)|SCNetwork|WKWebView|NSAppleScript|LSOpen|getaddrinfo|gethostby|[^A-Za-z.](socket|connect|sendto)\(' \
     Sources --include='*.swift'; then
  echo 'DiscoBar must not use the network' >&2
  exit 1
fi
# contentsOf: can also download: only the temporary file written by SystemReport may be read this way.
if [[ "$(count 'contentsOf(URL)?:')" -ne 1 ]] || ! grep -Fq 'Data(contentsOf: outputURL)' Sources/DiscoBar/SystemReport.swift; then
  echo 'Only SystemReport may read a URL, and only its own file' >&2
  exit 1
fi
frameworks="$(grep -rhE '^[[:space:]]*(@[^ ]+ )*import ' Sources --include='*.swift' | awk '{print $NF}' | sort -u | tr '\n' ' ')"
commands="$(grep -rhoE '"/(usr|bin|sbin|opt)/[^"]*"' Sources --include='*.swift' | sort -u | tr '\n' ' ')"
if [[ "$frameworks" != 'AppKit CoreServices DiskArbitration Foundation IOKit ServiceManagement UserNotifications ' ||
      "$commands" != '"/bin/ps" "/usr/bin/tmutil" "/usr/sbin/diskutil" ' ]]; then
  printf 'Unexpected framework or command: %s %s\n' "$frameworks" "$commands" >&2
  exit 1
fi
echo 'PASS: one web address, opened only by a click, and no network use'
TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TMPDIR"' EXIT
# Ejector+System.swift and DiskProbe+System.swift stay out: these tests cannot reach a real disk.
# LoginItem+System.swift and Notifier.swift stay out too: no login item and no permission request.
(cd Sources/DiscoBar && swiftc \
  DiskSpacePolicy.swift EjectionSafetyPolicy.swift PhysicalEjectionPolicy.swift APFSPhysicalStorePolicy.swift \
  PhysicalStoreParentPolicy.swift DiskPartitionInventoryPolicy.swift APFSRolePolicy.swift \
  UnmountAuthorizationPolicy.swift ProcessResourceSample.swift ResourceHealthPolicy.swift \
  APFSContainerTopologyPolicy.swift Support.swift SystemReport.swift DiskSnapshot.swift \
  EjectionPolicy.swift EjectionMessages.swift Ejector.swift \
  LoginItemState.swift NotificationState.swift SingleInstance.swift AppVersion.swift VersionHistory.swift \
  ../../Tests/smoke/main.swift ../../Tests/smoke/EjectionTests.swift ../../Tests/smoke/MenuStateTests.swift \
  ../../Tests/smoke/VersionTests.swift -o "$TMPDIR/policy-tests")
"$TMPDIR/policy-tests"
# Same versions, same dates, same order in the app's version history and in the changelog.
history="$("$TMPDIR/policy-tests" --versions)"
changelog="$(grep '^## ' CHANGELOG.md | sed -e 's/^## //' -e 's/ – / /')"
if [[ -z "$history" || "$history" != "$changelog" ]]; then
  printf 'CHANGELOG.md and the version history differ:\n%s\n' "$(diff <(echo "$changelog") <(echo "$history") || true)" >&2
  exit 1
fi
echo 'PASS: CHANGELOG.md and version history have the same versions and dates'
# Info.plist is the only source of the current version: no other file in the app may contain one.
if grep -rnE '"[^"]*[0-9]+\.[0-9]+\.[0-9]+[^"]*"' Sources --include='*.swift' | grep -v '^Sources/DiscoBar/VersionHistory.swift:'; then
  echo 'Version numbers belong in Info.plist and VersionHistory.swift only' >&2
  exit 1
fi
if [[ "$(uname -s)" == Darwin ]]; then
  plutil -lint Resources/Info.plist Resources/PrivacyInfo.xcprivacy
  # The newest entry is the version being built, and the build number goes up by one with every version.
  plist_value() { plutil -extract "$1" raw Resources/Info.plist; }
  plist_version="$(plist_value CFBundleShortVersionString) $(plist_value DiscoBarReleaseDate)"
  if [[ "$plist_version" != "$(head -1 <<<"$history")" || "$(plist_value CFBundleVersion)" != "$(grep -c . <<<"$history")" ]]; then
    printf 'Info.plist says %s (build %s), the version history says %s (version number %s)\n' "$plist_version" \
      "$(plist_value CFBundleVersion)" "$(head -1 <<<"$history")" "$(grep -c . <<<"$history")" >&2
    exit 1
  fi
  echo 'PASS: Info.plist has the version and date of the newest entry'
  # macOS messages must use the same language as DiscoBar: Italian on an Italian Mac, English on any other.
  grep -Fxq 'AppLanguage.applyToSystemMessages()' Sources/DiscoBar/main.swift
  mkdir -p "$TMPDIR/Language.app/Contents/MacOS"
  cp Resources/Info.plist "$TMPDIR/Language.app/Contents/Info.plist"
  cp "$TMPDIR/policy-tests" "$TMPDIR/Language.app/Contents/MacOS/DiscoBar"
  check_language() {
    local answer
    answer="$("$TMPDIR/Language.app/Contents/MacOS/DiscoBar" --language -AppleLanguages "$1")"
    if [[ "$answer" != "$2" ]]; then
      printf 'Wrong language with %s: %s\n' "$1" "$answer" >&2
      exit 1
    fi
    echo "PASS: macOS messages with $1"
  }
  check_language '(it-IT)' 'it: Impossibile espellere il disco.'
  check_language '(it-CH, en)' 'it: Impossibile espellere il disco.'
  check_language '(en-GB, it)' 'en: The disk could not be ejected.'
  check_language '(fr-FR)' 'en: The disk could not be ejected.'
  check_language '(fr-FR, it-IT)' 'en: The disk could not be ejected.'
fi
echo 'STATIC TESTS PASS (not a macOS AppKit build/test).'
