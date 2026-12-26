<p align="center"><img src="docs/icon-1024.png" width="128" alt="Icona di DiscoBar"></p>

# DiscoBar

Lo spazio libero di tutti i dischi collegati al Mac, nella barra dei menu.

[English](README.md) · Italiano

> **L'espulsione dei dischi è disabilitata.** Resta spenta in ogni build, compresa la release, finché DiscoBar non potrà dimostrare quale disco fisico sta per toccare. [Perché, e che cosa manca](docs/SAFETY.md) (in inglese). Ogni aiuto è benvenuto.

<p align="center"><img src="docs/menu-it.png" width="408" alt="Menu di DiscoBar con cinque dischi di esempio, divisi in locali, esterni e di rete. Backup ha l'etichetta Time Machine, Viaggi è in rosso con il 4% libero e la voce Espelli tutti i dischi esterni è disattivata."></p>
<p align="center"><em>DiscoBar con dischi di esempio: nomi e dimensioni sono inventati.</em></p>

## Stato

DiscoBar è in sviluppo. Non c'è ancora un'app da scaricare: si compila dai sorgenti. La build predefinita è in sola lettura.

## Che cosa fa

- Elenca i volumi montati per tipo: locali, esterni, di rete, immagini disco e ottici.
- Mostra spazio libero e percentuale, contando lo spazio eliminabile come fa il Finder.
- Tiene in vista nella barra dei menu un volume a tua scelta.
- Colora il valore di rosso quando lo spazio libero scende sotto una soglia: 5, 10, 15 o 20%.
- Etichetta i volumi Time Machine e avvisa quando non ha potuto verificarne uno.
- Mostra CPU, memoria e tempo di attività propri in fondo al menu.
- È in italiano e in inglese, secondo la lingua del sistema.

È scritta in Swift e AppKit, senza dipendenze di terze parti. Si aggiorna quando un volume viene montato, smontato o rinominato e al risveglio del Mac. Un timer da 30 secondi aggiorna lo spazio libero.

## Compilare e avviare

Servono macOS 13 o successivo e i Command Line Tools di Apple con Swift 5.9 o successivo. Dalla cartella del progetto:

```bash
./scripts/test_static.sh
./scripts/build_app.sh
open build/DiscoBar.app
```

DiscoBar si avvia dalla cartella `build` e non va messa in `/Applications`. Per chiuderla scegli **Esci** dal suo menu.

| | Predefinita (sola lettura) | Release (`DISCOBAR_RELEASE=1`) |
|---|---|---|
| Espulsione | Disabilitata | Disabilitata |
| Notifiche di spazio in esaurimento | Disabilitate | Attive, mai provate |
| Apertura al login | Disabilitata | Attiva, mai provata |
| Firma | Ad hoc, per il proprio Mac | Richiede un certificato Developer ID |
| App | `build/DiscoBar.app` | `build/release/DiscoBar.app` |

Le due build non condividono le impostazioni. Quella predefinita riporta "sola lettura" in cima al menu.

## Come si usa

| Azione | Risultato |
|---|---|
| Clic sull'icona nella barra dei menu | Apre l'elenco dei volumi |
| Clic sull'icona di un disco nella sua riga | Mostra quel disco nella barra dei menu |
| Clic sul resto della riga | Apre il volume nel Finder |
| Puntatore fermo su una riga | Mostra spazio libero e totale, percentuale usata ed eventuale stato Time Machine |
| **Impostazioni** | Unità, soglia di avviso, notifiche, apertura al login, versione |

## Limiti noti

- **L'espulsione è disabilitata**, anche nella release. La voce di menu si vede ma non è attiva.
- **Le notifiche non sono mai state provate.** La build predefinita le disattiva nel codice.
- **La release non è mai stata provata**: ne è stato controllato solo il codice, senza avviarla.
- **I 15 test XCTest non sono mai stati eseguiti.** Richiedono Xcode completo. I controlli di `test_static.sh` vengono eseguiti, ma riguardano la logica di decisione, non il menu né la lettura dei dischi.
- **Provata su un solo Mac**, con Apple Silicon. Mac Intel e altre versioni di macOS non sono stati provati.
- **Non esiste un'app firmata o notarizzata.**
- **Il riconoscimento di Time Machine è stato verificato su dischi reali solo con volumi APFS e ottici.** HFS+, exFAT, immagini disco e volumi di rete sono coperti solo dai controlli automatici.
- **Due dischi clonati possono essere confusi.** Se hanno lo stesso UUID di volume, un clic su uno può aprire l'altro.
- **L'accessibilità non è verificata.** Le righe dei dischi rispondono al mouse; VoiceOver e uso da tastiera non sono stati controllati.
- **L'uso prolungato non è stato misurato.** La memoria si è stabilizzata a circa 76 MiB in una prova di 15 minuti.
- **Le unità binarie sono ancora indicate come "GB"**, non "GiB".

## Contribuire

Issue e pull request sono benvenute in italiano o in inglese. Si comincia da [CONTRIBUTING.md](CONTRIBUTING.md). Il punto in cui serve più aiuto è l'elenco dei [requisiti di sicurezza mancanti](docs/SAFETY.md#what-is-needed-to-enable-ejection).

I documenti seguenti sono in inglese:

- [Architettura](docs/ARCHITECTURE.md)
- [Sicurezza delle espulsioni](docs/SAFETY.md)
- [Segnalazione delle vulnerabilità](SECURITY.md)
- [Assistenza](SUPPORT.md)
- [Codice di condotta](CODE_OF_CONDUCT.md)
- [Registro delle modifiche](CHANGELOG.md)

## Sostieni il progetto

DiscoBar è gratuita e open source. Se ti è utile, o se la riusi in un tuo progetto, puoi [offrirmi una birra](https://buymeacoffee.com/thedomix72) 🍺. È facoltativo e non dà diritto ad assistenza, funzioni o priorità.

## Origine e ispirazione

DiscoBar è un'app indipendente per la barra dei menu di macOS, ispirata a [FreeSpace](https://apps.apple.com/us/app/freespace/id457520846?mt=12) di Luma Fung (Lumus Work). Le due app condividono l'idea generale di mostrare nella barra dei menu lo spazio libero dei volumi locali, esterni e di rete.

DiscoBar ha una propria implementazione in Swift, basata sui framework pubblici di Apple, con particolare attenzione ad Apple Silicon, alla topologia APFS e alla sicurezza delle operazioni sui dischi. Non contiene codice, testi o grafica di FreeSpace. Non ne è un porting e non è affiliata al suo sviluppatore né approvata da lui.

## Licenza

[Apache License 2.0](LICENSE). Copyright 2026 TheDomiX. La licenza non concede l'uso del nome o dell'icona DiscoBar come marchio.
