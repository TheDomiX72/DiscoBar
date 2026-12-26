#!/usr/bin/env bash
# Uso: bash scripts/diagnose_disk_topology.sh [/Volumes/NomeDisco ...]
set -euo pipefail

if [[ "$(uname -s)" != "Darwin" ]]; then
  printf '%s\n' "Questa diagnostica richiede macOS." >&2
  exit 2
fi

if [[ ! -x /usr/sbin/diskutil ]]; then
  printf '%s\n' "diskutil non disponibile: nessuna operazione eseguita." >&2
  exit 2
fi

printf '\n\n'
printf '      |\n      |\n      |\n      |\n      V\n'
printf '\n=== DISCOBAR LAB | TOPOLOGIA DISCHI | SOLA LETTURA ===\n'
printf '%s\n' "Nessun disco verrà smontato o espulso; nessun permesso amministratore richiesto."
printf '%s\n' "Prima di condividere l'output, controllare nomi personali di volumi e backup."

printf '\n=== DISPOSITIVI E PARTIZIONI ===\n'
/usr/sbin/diskutil list

printf '\n=== CONTENITORI APFS E STORES FISICI ===\n'
if ! /usr/sbin/diskutil apfs list; then
  printf '%s\n' "Inventario APFS non disponibile: verificare separatamente."
fi

print_info() {
  local mount_path="$1"
  [[ -d "$mount_path" ]] || return 0
  printf '\n=== DETTAGLIO MOUNT: %s ===\n' "$mount_path"
  /usr/sbin/diskutil info "$mount_path" 2>&1 | /usr/bin/grep -E     'Device Identifier:|Part of Whole:|Device / Media Name:|Volume Name:|Mounted:|Mount Point:|File System Personality:|APFS Container Reference:|APFS Physical Store:|Protocol:|Device Location:|Ejectable:|Removable Media:|Read-Only Volume:' || true
}

print_info "/"
print_info "/System/Volumes/Data"
for mount_path in "$@"; do
  print_info "$mount_path"
done

printf '\n=== VERIFICA TERMINATA | NESSUNA MODIFICA AI DISCHI ===\n'
