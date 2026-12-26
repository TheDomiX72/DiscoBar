#!/usr/bin/env bash
# Diagnostica di sola lettura. Non esegue mount, unmount, fsck o eject.
set -euo pipefail

if [[ "$(/usr/bin/uname -s)" != "Darwin" ]]; then
  printf 'Questo controllo richiede macOS.\n' >&2
  exit 2
fi

cd "$(dirname "$0")/.."
printf '\n\n'
printf '      |\n      |\n      |\n      |\n      V\n'
printf '\n=== DISCOBAR LAB | TOPOLOGIA APFS | SOLA LETTURA ===\n'
printf 'Nessun mount/unmount, nessun sudo, nessun test di espulsione.\n'
printf 'Mostro solo identificatori tecnici e ruoli, non UUID o nomi.\n'

tmp="$(/usr/bin/mktemp -d)"
trap '/bin/rm -rf "$tmp"' EXIT
/usr/sbin/diskutil list -plist > "$tmp/all.plist"
/usr/sbin/diskutil apfs list > "$tmp/apfs.txt"
# Swift con più sorgenti ammette istruzioni top-level soltanto in main.swift.
/bin/cp scripts/apfs_topology_main.swift "$tmp/main.swift"
/usr/bin/swiftc \
  Sources/DiscoBar/APFSPhysicalStorePolicy.swift \
  Sources/DiscoBar/PhysicalStoreParentPolicy.swift \
  Sources/DiscoBar/DiskPartitionInventoryPolicy.swift \
  Sources/DiscoBar/APFSRolePolicy.swift \
  Sources/DiscoBar/APFSContainerTopologyPolicy.swift \
  "$tmp/main.swift" \
  -o "$tmp/apfs-report"
"$tmp/apfs-report" "$tmp/all.plist" "$tmp/apfs.txt"
