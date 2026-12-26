#!/usr/bin/env bash
set -euo pipefail

if [[ "$(uname -s)" != "Darwin" ]]; then
  printf 'Questa diagnostica richiede macOS.\n' >&2
  exit 2
fi

if [[ $# -eq 0 ]]; then
  printf 'Uso: bash scripts/inspect_apfs_identity.sh / /Volumes/NomeDisco disk3\n'
  exit 2
fi

printf '\n\n'
printf '      |\n      |\n      |\n      |\n      V\n'
printf '\n=== DISCOBAR LAB | CHIAVI APFS | SOLA LETTURA ===\n'
printf 'Solo interrogazioni diskutil info -plist e plutil. Nessuna espulsione.\n'

for target in "$@"; do
  printf '\n=== %s ===\n' "$target"
  if ! plist="$(/usr/sbin/diskutil info -plist "$target" 2>/dev/null)"; then
    printf 'Informazioni non disponibili.\n'
    continue
  fi
  found=0
  for key in DeviceIdentifier ParentWholeDisk APFSContainerReference APFSPhysicalStores APFSRole BusProtocol Internal Ejectable; do
    if value="$(printf '%s\n' "$plist" | /usr/bin/plutil -extract "$key" json -o - - 2>/dev/null)"; then
      printf '%s: %s\n' "$key" "$value"
      found=1
    fi
  done

  if [[ "$found" -eq 0 ]]; then
    printf '%s\n' "Nessuna delle chiavi plist richieste è disponibile su questo target."
  fi

  if [[ "$target" =~ ^disk[0-9]+s[0-9]+$ ]]; then
    printf '%s\n' "Campi testuali diskutil info (fallback di sola lettura):"
    if details="$(/usr/sbin/diskutil info "$target" 2>/dev/null)"; then
      matches="$(printf '%s\n' "$details" | /usr/bin/grep -E '^[[:space:]]*(Device Identifier|Part of Whole|Device Location|Protocol|APFS Physical Store|Device / Media Name|Volume Name):' || true)"
      if [[ -n "$matches" ]]; then
        printf '%s\n' "$matches"
      else
        printf '%s\n' "Nessun campo di topologia disponibile neppure nel formato testuale."
      fi
    else
      printf '%s\n' "diskutil info non disponibile per questo target."
    fi
  fi
done

printf '\n=== ANALISI COMPLETATA | NESSUN DATO MODIFICATO ===\n'
