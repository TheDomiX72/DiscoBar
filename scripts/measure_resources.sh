#!/usr/bin/env bash
# Sola lettura: misura CPU/RSS della build predefinita di DiscoBar, senza toccare dischi.
set -euo pipefail

if [[ "$(/usr/bin/uname -s)" != "Darwin" ]]; then
  printf 'Eseguire questa diagnostica solo su macOS.\n' >&2
  exit 2
fi

printf '\n\n'
printf '      |\n      |\n      |\n      |\n      V\n'
printf '\n=== DISCOBAR | PROFILO CPU/RAM | SOLA LETTURA ===\n'
printf 'Durata: circa 60 secondi; 7 letture a distanza di 10 secondi.\n'
printf 'Durante la misura lascia chiuso il menu di DiscoBar e non scollegare dischi.\n'

# Solo build/DiscoBar.app: non la release né una copia installata in /Applications.
pid_list="$(/usr/bin/pgrep -f '/build/DiscoBar[.]app/Contents/MacOS/DiscoBar' || true)"
if [[ -z "$pid_list" ]]; then
  printf '\nProcesso non trovato: apri build/DiscoBar.app e riprova.\n' >&2
  exit 3
fi
if [[ "$pid_list" == *$'\n'* ]]; then
  printf '\nTrovate piu istanze di DiscoBar: diagnostica interrotta per evitare confusione.\n' >&2
  exit 3
fi
pid="$pid_list"

printf '\nPID %s — lettura processo mirata, nessun sudo\n' "$pid"
printf 'Campione | %%CPU | RSS_KiB | Uptime\n'
for sample in 1 2 3 4 5 6 7; do
  if ! line="$(/bin/ps -p "$pid" -o %cpu= -o rss= -o etime= 2>/dev/null)"; then
    printf '\nProcesso terminato durante la misura (campione %s).\n' "$sample"
    exit 4
  fi
  printf '%s | %s\n' "$sample" "$line"
  if [[ "$sample" -lt 7 ]]; then /bin/sleep 10; fi
done

printf '\nNOTA: %%CPU di ps e una stima; RSS e memoria residente in KiB.\n'
printf 'Questa prova non misura il consumo energetico e non dimostra eventuali memory leak.\n'
printf '=== FINE DIAGNOSTICA | NESSUNA MODIFICA ===\n'
