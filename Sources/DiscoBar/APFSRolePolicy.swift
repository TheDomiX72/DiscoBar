import Foundation

/// Lettura in sola memoria dell'output di "diskutil apfs list".
/// Sono necessari i ruoli APFS effettivi, non il nome del volume.
enum APFSVolumeRole: Equatable {
    case backup
    case sidecar
    case system
    case data
    case recovery
    case preboot
    case vm
    case noSpecificRole
    case unknown

    init(label: String) {
        switch label {
        case "Backup": self = .backup
        case "Sidecar": self = .sidecar
        case "System": self = .system
        case "Data": self = .data
        case "Recovery": self = .recovery
        case "Preboot": self = .preboot
        case "VM": self = .vm
        case "No specific role": self = .noSpecificRole
        default: self = .unknown
        }
    }

    var isTimeMachineRelated: Bool {
        self == .backup || self == .sidecar
    }
}

/// Esito della verifica Time Machine per un singolo volume.
/// "unknown" va trattato come protetto: un errore di lettura non autorizza nulla.
enum TimeMachineProtection: Equatable {
    case protected
    case notProtected
    case unknown

    var blocksEjection: Bool { self != .notProtected }
}

enum APFSRolePolicy {
    /// File system che Time Machine non usa come destinazione locale.
    /// HFS+ manca di proposito: può contenere un backup e non ha ruoli da leggere.
    private static let fileSystemsWithoutBackups: Set<String> = [
        "exfat", "msdos", "ntfs", "cd9660", "udf", "cddafs"
    ]

    /// Un riconoscimento da tmutil resta valido anche se diskutil non è disponibile;
    /// viceversa il ruolo APFS Backup/Sidecar prevale sull'assenza da tmutil.
    static func isTimeMachine(mountListed: Bool, bsdName: String?,
                              roles: [String: APFSVolumeRole]) -> Bool {
        mountListed || (bsdName.flatMap { role(of: $0, in: roles)?.isTimeMachineRelated } ?? false)
    }

    /// Stato Time Machine di un volume montato.
    /// - destinations: punti di mount da tmutil; nil se la lettura è fallita.
    /// - roles: ruoli da diskutil; nil se il report è illeggibile. Conta solo per i volumi APFS.
    static func protection(mountPath: String, bsdName: String?, fileSystem: String?, isNetwork: Bool,
                           destinations: Set<String>?,
                           roles: [String: APFSVolumeRole]?) -> TimeMachineProtection {
        if isTimeMachine(mountListed: destinations?.contains(mountPath) ?? false,
                         bsdName: bsdName, roles: roles ?? [:]) { return .protected }
        guard destinations != nil else { return .unknown }
        if isNetwork { return .notProtected }

        guard let fileSystem = fileSystem?.lowercased() else { return .unknown }
        if fileSystem == "apfs" {
            guard let bsdName, let roles, let role = role(of: bsdName, in: roles),
                  role != .unknown else { return .unknown }
            return .notProtected
        }
        return fileSystemsWithoutBackups.contains(fileSystem) ? .notProtected : .unknown
    }

    /// Uno snapshot montato (disk4s1s1, come il volume di avvio) ha il ruolo del suo volume (disk4s1).
    private static func role(of bsdName: String, in roles: [String: APFSVolumeRole]) -> APFSVolumeRole? {
        if let role = roles[bsdName] { return role }
        guard let volume = bsdName.range(of: #"^disk[0-9]+s[0-9]+(?=s[0-9]+$)"#, options: .regularExpression)
        else { return nil }
        return roles[String(bsdName[volume])]
    }

    /// Punti di mount delle destinazioni da "tmutil destinationinfo -X".
    /// nil = formato inatteso. Senza destinazioni configurate tmutil restituisce un dizionario vuoto.
    static func timeMachineMounts(fromPlist data: Data) -> Set<String>? {
        guard let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return nil }
        guard let raw = plist["Destinations"] else { return plist.isEmpty ? [] : nil }
        guard let destinations = raw as? [[String: Any]] else { return nil }
        var mounts: Set<String> = []
        for destination in destinations {
            // Una destinazione configurata ma non montata non ha MountPoint.
            guard let value = destination["MountPoint"] else { continue }
            guard let mount = value as? String, !mount.isEmpty else { return nil }
            mounts.insert(mount)
        }
        return mounts
    }

    /// Restituisce nil per report vuoti, con ID illeggibili o duplicati, o senza alcun ruolo leggibile.
    /// Se è illeggibile solo il ruolo di un volume, quel volume è .unknown e gli altri restano validi.
    /// Un errore di lettura non deve attribuire ruoli a dispositivi diversi.
    static func parse(_ report: String) -> [String: APFSVolumeRole]? {
        let pattern = #"^[\s|]*APFS Volume Disk \(Role\):\s+(disk[0-9]+(?:s[0-9]+)+)(?:\s+(?:\(([^()]*)\)|(.*)))?\s*$"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        var result: [String: APFSVolumeRole] = [:]
        var hasReadableRole = false
        for line in report.split(separator: "\n", omittingEmptySubsequences: false) {
            guard line.contains("APFS Volume Disk (Role):") else { continue }
            let text = String(line)
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            guard let m = regex.firstMatch(in: text, range: range),
                  m.range == range,
                  let idRange = Range(m.range(at: 1), in: text) else { return nil }
            let id = String(text[idRange])
            guard result[id] == nil else { return nil }
            if let roleRange = Range(m.range(at: 2), in: text) {
                result[id] = APFSVolumeRole(label: String(text[roleRange]))
                hasReadableRole = true
            } else {
                result[id] = .unknown
            }
        }
        return hasReadableRole ? result : nil
    }
}
