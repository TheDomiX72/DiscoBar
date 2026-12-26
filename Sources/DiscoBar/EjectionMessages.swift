import Foundation

extension EjectionRefusal {
    /// Spiegazione per l'utente: che cosa blocca l'espulsione e, quando esiste, che cosa si può fare.
    var explanation: String {
        switch self {
        case .startupDisk:
            return tr("È sul disco di avvio di questo Mac.", "It is on this Mac's startup disk.")
        case .internalDisk:
            return tr("È su un disco interno.", "It is on an internal disk.")
        case .timeMachine(let volume):
            return tr("Il volume \"\(volume)\" è usato da Time Machine: DiscoBar non espelle il disco che lo contiene.",
                      "The volume \"\(volume)\" is used by Time Machine: DiscoBar does not eject the disk that holds it.")
        case .timeMachineUnreadable:
            return tr("Non riesco a sapere se Time Machine usa questo disco, quindi non lo espello. Riprova tra poco o usa il Finder.",
                      "DiscoBar cannot tell whether Time Machine uses this disk, so it will not eject it. Try again shortly or use Finder.")
        case .unverified(let volume, let reason):
            return tr("Non posso escludere che \"\(volume)\" contenga un backup di Time Machine. ",
                      "DiscoBar cannot rule out that \"\(volume)\" holds a Time Machine backup. ") + reason.explanation
        case .structureUnreadable:
            return tr("Non riesco a verificare che cosa contiene il disco, quindi non lo espello. Riprova tra poco o usa il Finder.",
                      "DiscoBar cannot verify what the disk contains, so it will not eject it. Try again shortly or use Finder.")
        case .multipleDisks:
            return tr("Il volume è distribuito su più dischi fisici (RAID o Fusion Drive). Usa il Finder.",
                      "The volume spans several physical disks (RAID or Fusion Drive). Use Finder.")
        case .duplicateUUID(let volume):
            return tr("Un altro volume collegato ha lo stesso identificativo di \"\(volume)\": probabilmente è un clone. Scollega dal Finder uno dei due dischi, poi riprova.",
                      "Another connected volume has the same identifier as \"\(volume)\": it is probably a clone. Eject one of the two disks in Finder, then try again.")
        case .changed:
            return tr("Il disco è cambiato da quando lo hai scelto. Controlla l'elenco aggiornato e riprova.",
                      "The disk has changed since you chose it. Check the updated list and try again.")
        }
    }
}

extension EjectionRefusal.Unverified {
    var explanation: String {
        switch self {
        case .notMounted:
            return tr("È una partizione HFS+ non montata: montala con Utility Disco, poi riprova.",
                      "It is an HFS+ partition that is not mounted: mount it with Disk Utility, then try again.")
        case .backupFolderUnreadable:
            return tr("macOS non mi permette di leggerlo: controlla Impostazioni di Sistema > Privacy e sicurezza > File e cartelle.",
                      "macOS does not let DiscoBar read it: check System Settings > Privacy & Security > Files and Folders.")
        case .unrecognizedRole:
            return tr("Ha un ruolo APFS che DiscoBar non riconosce. Usa il Finder.",
                      "It has an APFS role that DiscoBar does not recognize. Use Finder.")
        case .unrecognizedFormat(let format):
            let detail = format.isEmpty ? "" : " (\(format))"
            return tr("Ha un formato che DiscoBar non riconosce\(detail). Usa il Finder.",
                      "It has a format that DiscoBar does not recognize\(detail). Use Finder.")
        }
    }
}

/// Un errore di macOS durante l'espulsione, spiegato all'utente.
enum EjectionFailure {
    /// `appName` traduce in un nome il processo che, secondo macOS, sta usando il disco.
    static func explanation(_ error: Error, appName: (pid_t) -> String?) -> String {
        let error = error as NSError
        var lines = [error.localizedDescription]
        if let pid = error.userInfo[NSFileManagerUnmountDissentingProcessIdentifierErrorKey] as? NSNumber,
           let app = appName(pid.int32Value) {
            lines.append(tr("Lo sta usando: ", "In use by: ") + app)
        } else if error.domain == NSCocoaErrorDomain && error.code == NSFileManagerUnmountBusyError {
            lines.append(tr("Un programma potrebbe avere ancora un file aperto: chiudilo e riprova.",
                            "An app may still have a file open: close it and try again."))
        }
        lines.append(tr("Non scollegare il disco. DiscoBar non forza mai l'espulsione.",
                        "Do not disconnect the disk. DiscoBar never forces an ejection."))
        return lines.joined(separator: "\n")
    }
}

extension EjectionPlan {
    /// "Archivio" oppure "Vecchio (non montato)"
    private static func label(_ volume: Volume) -> String {
        volume.isMounted ? volume.name : volume.name + tr(" (non montato)", " (not mounted)")
    }

    /// Conferma quando lo stesso disco contiene altri volumi.
    var confirmationDetails: String {
        tr("Lo stesso disco contiene anche questi volumi, che verranno espulsi insieme:",
           "The same disk also holds these volumes, which will be ejected with it:")
            + "\n" + listedVolumes.map { "• " + Self.label($0) }.joined(separator: "\n")
            + "\n\n" + tr("Per smontare solo \"\(name)\", annulla e fai ⌥-clic su ⏏.",
                          "To unmount \"\(name)\" only, cancel and ⌥-click ⏏.")
    }

    /// Una riga per disco in "Espelli tutti": "Foto, Archivio".
    var diskSummary: String { ([name] + listedVolumes.map(Self.label)).joined(separator: ", ") }
}
