#!/usr/bin/env bash
set -euo pipefail
if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "Questa diagnostica richiede macOS" >&2
  exit 2
fi
cd "$(dirname "$0")/.."
echo
echo
printf '      |\n      |\n      |\n      |\n      V\n'
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
/usr/sbin/diskutil list -plist > "$TMP/partitions.plist"
cp scripts/inventory_main.swift "$TMP/main.swift"
swiftc Sources/DiscoBar/DiskPartitionInventoryPolicy.swift "$TMP/main.swift" -o "$TMP/read-inventory"
"$TMP/read-inventory" "$TMP/partitions.plist"
