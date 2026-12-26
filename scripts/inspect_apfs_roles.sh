#!/usr/bin/env bash
set -euo pipefail

if [[ "$(/usr/bin/uname -s)" != "Darwin" ]]; then
  printf '%s\n' "Questa diagnostica richiede macOS." >&2
  exit 2
fi

printf '\n\n'
printf '      |\n      |\n      |\n      |\n      V\n'
printf '\n=== DISCOBAR LAB | RUOLI APFS | SOLA LETTURA ===\n'
printf '%s\n' "Le righe mostrate contengono solo identificatori e ruoli, non nomi o UUID."
printf '%s\n' "Non e prevista alcuna operazione di espulsione o scrittura sui dischi."

tmp="$(/usr/bin/mktemp)"
trap '/bin/rm -f "$tmp"' EXIT

if ! /usr/sbin/diskutil apfs list > "$tmp"; then
  printf '%s\n' "Lettura APFS non riuscita: nessuna conclusione sui ruoli." >&2
  exit 1
fi

if ! /usr/bin/grep -E 'APFS Container Reference:|APFS Physical Store Disk:|APFS Volume Disk \(Role\):' "$tmp"; then
  printf '%s\n' "Nessun identificatore/ruolo nel formato atteso. Non interpretare come assenza di volumi."
  exit 3
fi

printf '\n=== FINE LETTURA | RUOLI DA VERIFICARE ===\n'
