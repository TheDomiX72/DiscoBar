<p align="center"><img src="docs/icon-1024.png" width="128" alt="Icona di DiscoBar"></p>

# DiscoBar

Lo spazio libero di tutti i dischi collegati al Mac, nella barra dei menu.

[English](README.md) · Italiano

> **L'espulsione è prudente per scelta.** DiscoBar controlla che cosa contiene il disco fisico subito prima di agire, non forza mai e non espelle mai un disco che contiene anche un backup di Time Machine. Quando non riesce a controllare, rifiuta e spiega perché. [Come decide](docs/SAFETY.md) (in inglese).
>
> Finora è stata provata su immagini disco APFS, HFS+ ed exFAT e su una scheda SD ext4. Restano da provare dischi USB, dischi Time Machine reali e volumi di rete.

<p align="center"><img src="docs/menu-it.png" width="408" alt="Menu di DiscoBar con cinque dischi di esempio, divisi in locali, esterni e di rete. Backup ha l'etichetta Time Machine, Viaggi è in rosso con il 4% libero. I dischi esterni e di rete hanno il pulsante di espulsione, tranne Backup."></p>
<p align="center"><em>DiscoBar con dischi di esempio: nomi e dimensioni sono inventati.</em></p>

## Stato

DiscoBar è in sviluppo. Non c'è ancora un'app da scaricare: si compila dai sorgenti.

## Che cosa fa

- Elenca i volumi montati per tipo: locali, esterni, di rete, immagini disco e ottici.
- Mostra spazio libero e percentuale, contando lo spazio eliminabile come fa il Finder.
- Tiene in vista nella barra dei menu un volume a tua scelta.
- Colora il valore di rosso quando lo spazio libero scende sotto una soglia: 5, 10, 15 o 20%.
- Etichetta i volumi Time Machine e avvisa quando non ha potuto verificarne uno.
- Espelle dischi esterni, immagini disco, dischi ottici e volumi di rete, uno alla volta o tutti insieme.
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

DiscoBar si avvia dalla cartella `build`. Deve stare in `/Applications` solo per usare **Apri al login**. Per chiuderla scegli **Esci** dal suo menu.

| | Predefinita | Release (`DISCOBAR_RELEASE=1`) |
|---|---|---|
| Espulsione, notifiche, apertura al login | Disponibili | Disponibili |
| Firma | Ad hoc, per il proprio Mac | Richiede un certificato Developer ID |
| App | `build/DiscoBar.app` | `build/release/DiscoBar.app` |

Le due build non condividono le impostazioni.

## Come si usa

| Azione | Risultato |
|---|---|
| Clic sull'icona nella barra dei menu | Apre l'elenco dei volumi |
| Clic sull'icona di un disco nella sua riga | Mostra quel disco nella barra dei menu |
| Clic sul resto della riga | Apre il volume nel Finder |
| Clic su ⏏ | Espelle tutto il disco. Se contiene altri volumi, DiscoBar li elenca e chiede conferma |
| ⌥-clic su ⏏ | Smonta solo quel volume; il disco resta collegato |
| **Espelli tutti i dischi esterni** | Elenca i dischi e chiede conferma, poi li espelle uno alla volta. I volumi di rete sono esclusi |
| Puntatore fermo su una riga | Mostra spazio libero e totale, percentuale usata ed eventuale stato Time Machine |
| **Impostazioni** | Unità, soglia di avviso, notifiche, apertura al login, versione |
| **Impostazioni > DiscoBar v…** | Apre la finestra Info. Lì un clic sulla versione mostra la Cronologia, con tutte le modifiche di ogni versione. **Offrimi una birra** apre una pagina web nel browser |

**Notifiche** e **Apri al login** sono spente finché non le attivi in **Impostazioni**:

- **Notifiche** avvisa quando un disco sta finendo lo spazio e quando un'espulsione è completata. macOS chiede il permesso al primo clic. Se lo neghi, la voce lo dice e apre Impostazioni di Sistema.
- **Apri al login** mostra lo stato riferito da macOS, compreso "approvazione richiesta". Se hai già aggiunto DiscoBar a mano agli elementi login, lo dice invece di aggiungerla due volte.

Resta aperta una sola copia di DiscoBar. Se ne apri una seconda da un'altra cartella, ti avvisa e si chiude.

## Limiti noti

- **L'espulsione non è ancora stata provata su dischi USB fisici, dischi Time Machine reali e volumi di rete.** È stata provata su immagini disco APFS, HFS+ ed exFAT e su una scheda SD in formato ext4, con un driver di terze parti.
- **Alcuni dischi vengono rifiutati di proposito**: volumi RAID, Fusion e Xsan, e dischi con una partizione non montata che è HFS+ o di tipo sconosciuto. Per questi si usa il Finder.
- **Notifiche e Apri al login sono state provate solo in parte su un Mac reale**, con la 1.2.1 e poi la 1.2.2 installate in `/Applications`.
  - Provato: attivazione delle due voci dal menu, compreso il permesso di macOS per le notifiche; finestra Info e Cronologia; seconda copia aperta da un'altra cartella, che avvisa e si chiude; aggiornamento dalla 1.2.1 alla 1.2.2, dopo il quale entrambe le voci sono rimaste attive.
  - Non ancora provato: arrivo della notifica dopo un'espulsione o per spazio in esaurimento; apertura di DiscoBar dopo l'uscita e il rientro nella sessione.
- **macOS può considerare ogni nuova build un'app diversa**, perché la firma ad hoc cambia insieme al codice. Nell'unico aggiornamento provato le due voci sono rimaste attive, ma non è garantito: dopo un aggiornamento controlla le due voci in **Impostazioni**. Solo una firma Developer ID dà all'app un'identità stabile.
- **La release non è mai stata provata**: ne è stato controllato solo il codice, senza avviarla.
- **I 15 test XCTest non sono mai stati eseguiti.** Richiedono Xcode completo. I controlli di `test_static.sh` vengono eseguiti, ma riguardano la logica di decisione, non il menu né la lettura dei dischi.
- **Provata su un solo Mac**, con Apple Silicon. Mac Intel e altre versioni di macOS non sono stati provati.
- **Non esiste un'app firmata o notarizzata.**
- **Il riconoscimento di Time Machine è stato verificato su volumi reali APFS, ottici ed ext4, e su immagini disco APFS, HFS+ ed exFAT.** Dischi fisici HFS+ ed exFAT, dischi Time Machine reali, altri formati e volumi di rete sono coperti solo dai controlli automatici.
- **Due dischi clonati non si possono espellere finché sono collegati entrambi.** Due volumi con lo stesso UUID sono elencati separatamente, ma DiscoBar rifiuta di espellerli.
- **L'accessibilità non è verificata.** Le righe dei dischi rispondono al mouse; VoiceOver e uso da tastiera non sono stati controllati.
- **L'uso prolungato non è stato misurato.** La memoria si è stabilizzata a circa 76 MiB in una prova di 15 minuti.
- **Le unità binarie sono ancora indicate come "GB"**, non "GiB".

## Contribuire

Issue e pull request sono benvenute in italiano o in inglese. Si comincia da [CONTRIBUTING.md](CONTRIBUTING.md). Le modifiche all'espulsione seguono le [regole di sicurezza](docs/SAFETY.md).

I documenti seguenti sono in inglese:

- [Architettura](docs/ARCHITECTURE.md)
- [Sicurezza delle espulsioni](docs/SAFETY.md)
- [Segnalazione delle vulnerabilità](SECURITY.md)
- [Assistenza](SUPPORT.md)
- [Codice di condotta](CODE_OF_CONDUCT.md)
- [Registro delle modifiche](CHANGELOG.md)

## Sostieni il progetto

DiscoBar è gratuita e open source. Se ti è utile, o se la riusi in un tuo progetto, puoi [offrirmi una birra](https://buymeacoffee.com/thedomix72) 🍺. È facoltativo e non dà diritto ad assistenza, funzioni o priorità. Lo stesso collegamento è nella finestra Info. DiscoBar lo apre solo se ci fai clic e non si collega mai a Internet da sola.

## Origine e ispirazione

DiscoBar è un'app indipendente per la barra dei menu di macOS, ispirata a [FreeSpace](https://apps.apple.com/us/app/freespace/id457520846?mt=12) di Luma Fung (Lumus Work). Le due app condividono l'idea generale di mostrare nella barra dei menu lo spazio libero dei volumi locali, esterni e di rete.

DiscoBar ha una propria implementazione in Swift, basata sui framework pubblici di Apple, con particolare attenzione ad Apple Silicon, alla topologia APFS e alla sicurezza delle operazioni sui dischi. Non contiene codice, testi o grafica di FreeSpace. Non ne è un porting e non è affiliata al suo sviluppatore né approvata da lui.

## Licenza

[Apache License 2.0](LICENSE). Copyright 2026 TheDomiX. La licenza non concede l'uso del nome o dell'icona DiscoBar come marchio.
