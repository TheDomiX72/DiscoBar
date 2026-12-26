import Foundation

/// Un testo nelle due lingue dell'app: il compilatore non ne accetta una sola.
struct Bilingual: Equatable {
    let it: String, en: String
    init(_ it: String, _ en: String) { self.it = it; self.en = en }
    func text(italian: Bool = AppLanguage.isItalian) -> String { italian ? it : en }
}

/// Tutto ciò che è cambiato per chi usa l'app, versione per versione, dalla più recente.
/// I dettagli tecnici sono in CHANGELOG.md. test_static.sh confronta versioni e date con CHANGELOG e Info.plist.
struct Release {
    let version: String
    let date: ReleaseDate
    let title: Bilingual
    let changes: [Bilingual]

    private init(_ version: String, _ date: String, _ title: Bilingual, _ changes: [Bilingual]) {
        self.version = version
        self.date = ReleaseDate(date)!      // i test leggono tutte le voci
        self.title = title
        self.changes = changes
    }

    static let all: [Release] = [
        Release("1.2.2", "2026-12-26", Bilingual("Una birra per chi ha creato DiscoBar", "A beer for the author of DiscoBar"), [
            Bilingual("Nella finestra Info, sotto la firma, c'è la riga \"Offrimi una birra\". È facoltativa e non sblocca nulla.",
                      "In the About window, below the signature, there is a \"Buy me a beer\" line. It is optional and unlocks nothing."),
            Bilingual("Un clic su quella riga apre una pagina web nel tuo browser. DiscoBar non si collega a Internet da sola e non conta i clic.",
                      "Clicking that line opens a web page in your browser. DiscoBar never connects to the Internet by itself and does not count clicks."),
            Bilingual("Nella finestra Info il tasto Tab passa dalla versione alla birra e la barra spaziatrice apre la riga selezionata.",
                      "In the About window, Tab moves between the version and the beer line, and the space bar opens the selected one.")
        ]),
        Release("1.2.1", "2026-12-26", Bilingual("Notifiche, apertura al login e Cronologia", "Notifications, launch at login and version history"), [
            Bilingual("Puoi attivare le notifiche: ti avvisano quando un disco sta finendo lo spazio e quando un'espulsione è riuscita.",
                      "You can turn on notifications: they tell you when a disk is running out of space and when an ejection is complete."),
            Bilingual("Al primo clic su \"Notifiche\", macOS chiede il permesso. Se lo neghi, la voce lo dice e apre le impostazioni giuste.",
                      "The first time you click \"Notifications\", macOS asks for permission. If you refuse, the item says so and opens the right settings."),
            Bilingual("Se un disco è già quasi pieno quando attivi le notifiche, vieni avvisato anche per quello.",
                      "If a disk is already almost full when you turn on notifications, you are told about that one too."),
            Bilingual("Con \"Apri al login\", DiscoBar si apre da sola quando accedi al Mac. L'app deve stare nella cartella Applicazioni: altrove la voce è grigia e spiega perché.",
                      "With \"Launch at Login\", DiscoBar opens by itself when you log in to your Mac. The app must be in the Applications folder: elsewhere the item is grey and explains why."),
            Bilingual("La spunta di \"Apri al login\" mostra lo stato vero di macOS, anche quando manca la tua approvazione.",
                      "The \"Launch at Login\" check mark shows the real macOS state, even when your approval is still missing."),
            Bilingual("Se DiscoBar è già negli elementi login di macOS, la voce lo dice e non la aggiunge una seconda volta.",
                      "If DiscoBar is already in the macOS Login Items, the item says so and does not add it a second time."),
            Bilingual("Se macOS rifiuta di cambiare \"Apri al login\", una finestra spiega il motivo.",
                      "If macOS refuses to change \"Launch at Login\", a window explains why."),
            Bilingual("\"Notifiche\" e \"Apri al login\" restano spente finché non le attivi tu.",
                      "\"Notifications\" and \"Launch at Login\" stay off until you turn them on."),
            Bilingual("Resta aperta una sola DiscoBar: se ne apri una seconda copia da un'altra cartella, ti avvisa e si chiude.",
                      "Only one DiscoBar stays open: if you open a second copy from another folder, it tells you and closes."),
            Bilingual("La finestra Info mostra la versione e il giorno in cui è uscita.",
                      "The About window shows the version and the day it was released."),
            Bilingual("Un clic sulla versione nella finestra Info apre questa Cronologia: tutte le modifiche di tutte le versioni, in italiano e in inglese, anche senza Internet.",
                      "Clicking the version in the About window opens this version history: every change in every version, in English and Italian, even without Internet."),
            Bilingual("In fondo alle Impostazioni la voce della versione è più breve, per esempio \"DiscoBar v1.2.1\".",
                      "At the bottom of Settings the version item is shorter, for example \"DiscoBar v1.2.1\".")
        ]),
        Release("1.2.0", "2026-12-26", Bilingual("L'espulsione è tornata, con nuovi controlli", "Ejection is back, with new checks"), [
            Bilingual("Il pulsante ⏏ è tornato accanto a dischi esterni, immagini disco, dischi ottici e dischi di rete.",
                      "The ⏏ button is back next to external disks, disk images, optical discs and network disks."),
            Bilingual("Un clic su ⏏ espelle tutto il disco. Se tieni premuto ⌥, smonta solo quel volume e il disco resta collegato.",
                      "Clicking ⏏ ejects the whole disk. If you hold ⌥, it unmounts only that volume and the disk stays connected."),
            Bilingual("Se sullo stesso disco ci sono altri volumi, DiscoBar li elenca e ti chiede conferma. Le piccole partizioni di servizio vengono controllate ma non elencate.",
                      "If the same disk holds other volumes, DiscoBar lists them and asks you to confirm. Small service partitions are checked but not listed."),
            Bilingual("È tornata anche la voce \"Espelli tutti i dischi esterni\". Prima mostra quali dischi espelle e quali restano collegati, poi li espelle uno alla volta, cominciando dalle immagini disco. I dischi di rete sono esclusi.",
                      "\"Eject All External Disks\" is back too. It first shows which disks it will eject and which stay connected, then ejects them one at a time, starting with disk images. Network disks are not included."),
            Bilingual("Prima di espellere, DiscoBar ricontrolla tutto il disco, comprese le parti che il Finder non mostra.",
                      "Before ejecting, DiscoBar checks the whole disk again, including the parts Finder does not show."),
            Bilingual("Il disco di avvio e i dischi interni non vengono mai espulsi.",
                      "The startup disk and internal disks are never ejected."),
            Bilingual("I dischi con un backup di Time Machine non vengono mai espulsi. Basta un volume di Time Machine per proteggere tutto il disco.",
                      "Disks with a Time Machine backup are never ejected. One Time Machine volume is enough to protect the whole disk."),
            Bilingual("Se ti fermi con il puntatore su un disco di Time Machine, DiscoBar ti dice che non lo espelle.",
                      "If you hover over a Time Machine disk, DiscoBar tells you that it does not eject it."),
            Bilingual("Se DiscoBar non riesce a controllare un disco, non lo espelle e ti spiega perché.",
                      "If DiscoBar cannot check a disk, it does not eject it and explains why."),
            Bilingual("Se i controlli durano troppo, DiscoBar li interrompe e non espelle nulla.",
                      "If the checks take too long, DiscoBar stops them and ejects nothing."),
            Bilingual("Se il disco è cambiato dopo la tua scelta, non viene espulso.",
                      "If the disk changed after you chose it, it is not ejected."),
            Bilingual("Finché un'espulsione è in corso non se ne può avviare un'altra.",
                      "While an ejection is running, you cannot start another one."),
            Bilingual("Se un'espulsione non riesce, te lo dice una finestra con la spiegazione, non più una notifica.",
                      "If an ejection fails, a window tells you and explains why, instead of a notification."),
            Bilingual("L'espulsione non viene mai forzata.",
                      "Ejection is never forced."),
            Bilingual("Se un disco è in uso, il messaggio dice quale app lo sta usando. Se macOS non lo comunica, ti consiglia di chiudere i file aperti.",
                      "If a disk is in use, the message says which app is using it. If macOS does not say, it suggests closing open files."),
            Bilingual("Se alcuni volumi restano montati, DiscoBar li elenca e ti dice di non scollegare il disco.",
                      "If some volumes are still mounted, DiscoBar lists them and tells you not to disconnect the disk."),
            Bilingual("Mentre espelle, la barra dei menu mostra che cosa sta succedendo e poi il risultato.",
                      "During an ejection, the menu bar shows what is happening and then the result."),
            Bilingual("Due dischi clonati hanno righe separate, quindi un clic non agisce più sull'altro. Non si possono espellere finché sono collegati entrambi.",
                      "Two cloned disks have separate rows, so a click no longer acts on the other one. They cannot be ejected while both are connected."),
            Bilingual("I dischi in formato Mac OS esteso senza backup non risultano più \"non verificati\". Lo stesso vale per i formati che Time Machine non usa, come ext4.",
                      "Mac OS Extended disks without a backup are no longer shown as \"not verified\". The same goes for formats that Time Machine does not use, such as ext4."),
            Bilingual("Una cartella di rete usata da Time Machine viene riconosciuta anche quando Time Machine non la sta usando.",
                      "A network folder used by Time Machine is recognized even when Time Machine is not using it."),
            Bilingual("I messaggi di macOS mostrati da DiscoBar sono nella stessa lingua dell'app.",
                      "macOS messages shown by DiscoBar are in the same language as the app."),
            Bilingual("La scritta \"sola lettura\" in cima al menu non c'è più.",
                      "The \"read-only\" label at the top of the menu is gone."),
            Bilingual("\"Notifiche\" e \"Apri al login\" non erano ancora disponibili.",
                      "\"Notifications\" and \"Launch at Login\" were not available yet."),
            Bilingual("Questa versione mostrava ancora il numero 1.1.1.",
                      "This version still showed the number 1.1.1.")
        ]),
        Release("1.1.2", "2026-12-26", Bilingual("Nome DiscoBar e righe più leggibili", "The DiscoBar name and clearer rows"), [
            Bilingual("L'app si chiama di nuovo DiscoBar, non più DiscoBar LAB.",
                      "The app is called DiscoBar again, no longer DiscoBar LAB."),
            Bilingual("Nella barra dei menu restano solo l'icona e lo spazio libero, senza la scritta \"LAB\".",
                      "The menu bar shows only the icon and the free space, without the word \"LAB\"."),
            Bilingual("In cima al menu c'è scritto \"DiscoBar · sola lettura\": anche questa versione non poteva espellere dischi.",
                      "The top of the menu says \"DiscoBar · read-only\": this version could not eject disks either."),
            Bilingual("Un nome di disco troppo lungo finisce con … e non copre più le scritte \"Time Machine\" e \"sola lettura\".",
                      "A disk name that is too long ends with … and no longer hides the \"Time Machine\" and \"read-only\" labels."),
            Bilingual("Lo spazio libero è allineato a destra in tutte le righe.",
                      "Free space is aligned to the right in every row."),
            Bilingual("Se DiscoBar non riesce a capire se un disco è usato da Time Machine, lo dice quando ti fermi con il puntatore sulla riga.",
                      "If DiscoBar cannot tell whether a disk is used by Time Machine, it says so when you hover over the row."),
            Bilingual("Un volume insolito non impedisce più di riconoscere gli altri dischi di Time Machine.",
                      "One unusual volume no longer prevents the other Time Machine disks from being recognized."),
            Bilingual("\"Notifiche\" e \"Apri al login\" sono grigie e spiegano che non sono disponibili in questa versione.",
                      "\"Notifications\" and \"Launch at Login\" are grey and explain that they are not available in this version."),
            Bilingual("Il testo che compare fermando il puntatore sull'icona nella barra dei menu è nella lingua del Mac.",
                      "The text shown when you hover over the menu bar icon is in your Mac's language."),
            Bilingual("Le impostazioni ripartono da zero: quelle di DiscoBar LAB non vengono copiate.",
                      "Settings start from scratch: those of DiscoBar LAB are not copied."),
            Bilingual("Questa versione mostrava ancora il numero 1.1.1.",
                      "This version still showed the number 1.1.1.")
        ]),
        Release("1.1.1", "2026-11", Bilingual("Versione privata in sola lettura", "Private read-only version"), [
            Bilingual("Questa versione mostra i dischi ma non può espellerli: i pulsanti ⏏ non ci sono e \"Espelli tutti i dischi esterni\" è grigia.",
                      "This version shows disks but cannot eject them: there are no ⏏ buttons and \"Eject All External Disks\" is grey."),
            Bilingual("È un'app separata, DiscoBar LAB, con impostazioni proprie: può stare accanto alla 1.1.0. La scritta \"LAB\" compare nel menu e nella barra dei menu.",
                      "It is a separate app, DiscoBar LAB, with its own settings: it can sit next to 1.1.0. The word \"LAB\" appears in the menu and in the menu bar."),
            Bilingual("\"Apri al login\" non è disponibile e le notifiche non arrivano.",
                      "\"Launch at Login\" is not available and notifications are not sent."),
            Bilingual("In fondo al menu trovi quanto processore e quanta memoria usa DiscoBar, e da quanto tempo è aperta.",
                      "The bottom of the menu shows how much processor and memory DiscoBar uses, and how long it has been open."),
            Bilingual("\"Esci\" è sempre l'ultima voce del menu.",
                      "\"Quit\" is always the last item in the menu."),
            Bilingual("DiscoBar riconosce più dischi di Time Machine, anche quando non sono tra quelli scelti per i backup di questo Mac.",
                      "DiscoBar recognizes more Time Machine disks, even when they are not among those chosen for this Mac's backups."),
            Bilingual("Se Time Machine non risponde, l'elenco dei dischi si aggiorna lo stesso.",
                      "If Time Machine does not answer, the list of disks still updates."),
            Bilingual("I dischi di rete hanno sempre la stessa icona, così un disco che non risponde non rallenta il menu.",
                      "Network disks always have the same icon, so one that does not answer does not slow down the menu."),
            Bilingual("Se cambi l'unità di misura o la soglia di avviso, le righe si aggiornano subito.",
                      "If you change the units or the warning threshold, the rows update right away."),
            Bilingual("Lo spazio libero non può più mostrare valori impossibili, come una percentuale superiore a 100.",
                      "Free space can no longer show impossible values, such as a percentage above 100."),
            Bilingual("Se colleghi o scolleghi più dischi insieme, l'elenco si aggiorna una volta sola.",
                      "If you connect or disconnect several disks together, the list updates only once."),
            Bilingual("Il menu si ridisegna solo quando cambia qualcosa.",
                      "The menu is redrawn only when something changes.")
        ]),
        Release("1.1.0", "2026-10", Bilingual("Finestra Info", "About window"), [
            Bilingual("C'è una finestra Info: si apre dalla voce della versione, in fondo alle Impostazioni.",
                      "There is an About window: open it from the version item at the bottom of Settings."),
            Bilingual("Mostra l'icona, la versione, il mese in cui è uscita e la firma dell'autore.",
                      "It shows the icon, the version, the month it was released and the author's signature."),
            Bilingual("Si chiude con il pulsante rosso, con \"Chiudi\" o con il tasto Esc.",
                      "Close it with the red button, with \"Close\" or with the Esc key.")
        ]),
        Release("1.0.0", "2026-10-26", Bilingual("Prima versione", "First version"), [
            Bilingual("DiscoBar mostra nella barra dei menu lo spazio libero di un disco.",
                      "DiscoBar shows the free space of a disk in the menu bar."),
            Bilingual("Il menu elenca tutti i dischi, divisi per tipo: locali, esterni, di rete, immagini disco e dischi ottici.",
                      "The menu lists every disk by type: local, external, network, disk images and optical discs."),
            Bilingual("Accanto a ogni disco ci sono lo spazio libero, lo stesso valore del Finder, e la percentuale.",
                      "Next to each disk are its free space, the same value as in Finder, and the percentage."),
            Bilingual("Un clic sull'icona di un disco lo mostra nella barra dei menu. La scelta viene ricordata e si può fare anche dalla voce \"Mostra nella barra dei menu\".",
                      "Clicking a disk's icon shows that disk in the menu bar. Your choice is remembered, and you can also make it from \"Show in Menu Bar\"."),
            Bilingual("Un clic sul resto della riga apre il disco nel Finder.",
                      "Clicking the rest of the row opens the disk in Finder."),
            Bilingual("Il pulsante ⏏ espelle un disco. Se tieni premuto ⌥, smonta solo quel volume.",
                      "The ⏏ button ejects a disk. If you hold ⌥, it unmounts only that volume."),
            Bilingual("La voce \"Espelli tutti i dischi esterni\" li espelle insieme.",
                      "\"Eject All External Disks\" ejects them together."),
            Bilingual("Una notifica dice se l'espulsione è riuscita o no.",
                      "A notification says whether the ejection worked or not."),
            Bilingual("Quando un disco ha poco spazio, il valore diventa rosso e arriva una sola notifica. La soglia si sceglie nelle Impostazioni: 5, 10, 15 o 20%, oppure nessun avviso.",
                      "When a disk is low on space, the value turns red and you get a single notification. You choose the threshold in Settings: 5, 10, 15 or 20%, or no warning."),
            Bilingual("I dischi di Time Machine sono riconosciuti e hanno un'etichetta.",
                      "Time Machine disks are recognized and labelled."),
            Bilingual("Nelle Impostazioni scegli unità di misura, soglia di avviso, notifiche e apertura al login.",
                      "In Settings you choose the units, the warning threshold, notifications and launch at login."),
            Bilingual("L'elenco si aggiorna da solo quando colleghi, scolleghi o rinomini un disco e quando il Mac si risveglia.",
                      "The list updates by itself when you connect, disconnect or rename a disk, and when your Mac wakes up."),
            Bilingual("Un disco di rete lento non blocca il menu.",
                      "A slow network disk does not freeze the menu."),
            Bilingual("Mentre il menu è aperto i valori si aggiornano senza spostare le righe.",
                      "While the menu is open, the values update without moving the rows."),
            Bilingual("DiscoBar ha la sua icona e mostra il numero di versione nel menu.",
                      "DiscoBar has its own icon and shows the version number in the menu."),
            Bilingual("È in italiano e in inglese, secondo la lingua del Mac.",
                      "It is in English and Italian, following your Mac's language.")
        ])
    ]

    /// "Versione attuale v1.2.1 · rilasciata il 26/12/2026 · 6 versioni in totale"
    static func summary(of current: AppVersion, italian: Bool = AppLanguage.isItalian) -> String {
        var parts = [(italian ? "Versione attuale " : "Current version ") + current.label]
        if let date = current.date {
            let when = date.text(italian: italian)
            parts.append(italian ? (date.day == nil ? "rilasciata a " : "rilasciata il ") + when : "released " + when)
        }
        parts.append(italian ? "\(all.count) versioni in totale" : "\(all.count) versions in total")
        return parts.joined(separator: " · ")
    }
}
