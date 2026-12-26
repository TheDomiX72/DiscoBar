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
# Fail closed: release privileges must require an explicit compiler switch.
grep -q '#if DISCOBAR_PRODUCTION' Sources/DiscoBar/Support.swift
grep -q 'guard !AppMode.isLab' Sources/DiscoBar/MenuController.swift
grep -q 'static let runtimeCertified = false' Sources/DiscoBar/UnmountAuthorizationPolicy.swift
grep -q 'guard UnmountAuthorizationPolicy.permitsUnmount' Sources/DiscoBar/MenuController.swift
grep -q 'identityVerified: false' Sources/DiscoBar/MenuController.swift
grep -q 'fullPhysicalInventoryVerified: false' Sources/DiscoBar/MenuController.swift
# Unverified Time Machine state must block ejection exactly like a protected volume.
grep -Fq 'isProtected: v.timeMachineProtection.blocksEjection' Sources/DiscoBar/MenuController.swift
grep -Fq 'isTimeMachine: v.timeMachineProtection.blocksEjection' Sources/DiscoBar/MenuController.swift
grep -Fq 'v.timeMachineProtection.blocksEjection' Sources/DiscoBar/VolumeRowView.swift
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
# The default build is read-only and keeps its own identifier and folder.
grep -Fq 'DISCOBAR_RELEASE="${DISCOBAR_RELEASE:-0}"' scripts/build_app.sh
grep -Fq 'Set :CFBundleIdentifier io.github.thedomix72.discobar.readonly' scripts/build_app.sh
grep -Fq 'OUT="build/release"' scripts/build_app.sh
TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TMPDIR"' EXIT
swiftc Sources/DiscoBar/DiskSpacePolicy.swift Sources/DiscoBar/EjectionSafetyPolicy.swift Sources/DiscoBar/PhysicalEjectionPolicy.swift Sources/DiscoBar/APFSPhysicalStorePolicy.swift Sources/DiscoBar/PhysicalStoreParentPolicy.swift Sources/DiscoBar/DiskPartitionInventoryPolicy.swift Sources/DiscoBar/APFSRolePolicy.swift Sources/DiscoBar/UnmountAuthorizationPolicy.swift Sources/DiscoBar/ProcessResourceSample.swift Sources/DiscoBar/ResourceHealthPolicy.swift Sources/DiscoBar/APFSContainerTopologyPolicy.swift Tests/smoke/main.swift -o "$TMPDIR/policy-tests"
"$TMPDIR/policy-tests"
if [[ "$(uname -s)" == Darwin ]]; then
  plutil -lint Resources/Info.plist Resources/PrivacyInfo.xcprivacy
fi
echo 'STATIC TESTS PASS (not a macOS AppKit build/test).'
