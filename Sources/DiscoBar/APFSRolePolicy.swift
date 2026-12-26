import Foundation

/// Ruoli dei volumi APFS riportati da diskutil (elenco completo in "man diskutil", APFS VOLUME ROLES).
/// Sono necessari i ruoli effettivi, non il nome del volume.
enum APFSVolumeRole: Equatable {
    case backup
    case sidecar
    case system
    case data
    case recovery
    case preboot
    case vm
    case otherSystem        // ruoli documentati che non riguardano Time Machine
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
        case "Update", "xART", "Hardware", "Installer", "Enterprise": self = .otherSystem
        case "No specific role": self = .noSpecificRole
        default: self = .unknown
        }
    }

    /// Campo "Roles" di diskutil apfs list -plist: un elenco, vuoto se il volume non ha ruoli.
    init(plistValue: Any?) {
        guard let labels = plistValue as? [String] else { self = .unknown; return }
        let roles = labels.map(APFSVolumeRole.init(label:))
        if let backup = roles.first(where: \.isTimeMachineRelated) { self = backup }
        else if roles.contains(.unknown) { self = .unknown }
        else { self = roles.first ?? .noSpecificRole }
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

/// Destinazioni configurate in Time Machine su questo Mac.
struct TimeMachineDestinations: Equatable {
    var mounts: Set<String> = []
    /// URL delle destinazioni di rete, montate o no.
    var networkURLs: [String] = []
}

enum APFSRolePolicy {
    /// I soli formati che Time Machine usa come destinazione locale (Xsan si chiama "acfs").
    /// Un volume montato con un altro formato non può contenere un suo backup.
    private static let formatsWithBackups = ["apfs", "hfs", "acfs", "xsan"]

    /// Un riconoscimento da tmutil resta valido anche se diskutil non è disponibile;
    /// viceversa il ruolo APFS Backup/Sidecar prevale sull'assenza da tmutil.
    static func isTimeMachine(mountListed: Bool, bsdName: String?,
                              roles: [String: APFSVolumeRole]) -> Bool {
        mountListed || (bsdName.flatMap { role(of: $0, in: roles)?.isTimeMachineRelated } ?? false)
    }

    /// Stato Time Machine di un volume montato.
    /// - destinations: punti di mount da tmutil; nil se la lettura è fallita.
    /// - roles: ruoli da diskutil; nil se il report è illeggibile. Conta solo per i volumi APFS.
    /// - hasBackupFolder: per HFS+, presenza di "Backups.backupdb"; nil se non verificabile.
    /// - networkSource: per la rete, il server e la condivisione montati ("//utente@server/condivisione").
    static func protection(mountPath: String, bsdName: String?, fileSystem: String?, isNetwork: Bool,
                           destinations: TimeMachineDestinations?,
                           roles: [String: APFSVolumeRole]?,
                           hasBackupFolder: Bool? = nil,
                           networkSource: String? = nil) -> TimeMachineProtection {
        if isTimeMachine(mountListed: destinations?.mounts.contains(mountPath) ?? false,
                         bsdName: bsdName, roles: roles ?? [:]) || hasBackupFolder == true { return .protected }
        guard let destinations else { return .unknown }
        if isNetwork { return networkProtection(source: networkSource, destinations: destinations.networkURLs) }

        guard let fileSystem = fileSystem?.lowercased(), !fileSystem.isEmpty else { return .unknown }
        if fileSystem == "apfs" {
            guard let bsdName, let roles, let role = role(of: bsdName, in: roles),
                  role != .unknown else { return .unknown }
            return .notProtected
        }
        // Un backup HFS+ è sempre in "Backups.backupdb": se la cartella non c'è, è un disco normale.
        if fileSystem == "hfs" { return hasBackupFolder == false ? .notProtected : .unknown }
        // "contains" e non "==": una variante di quei formati, mai vista prima, resta sconosciuta.
        return formatsWithBackups.contains(where: fileSystem.contains) ? .unknown : .notProtected
    }

    /// Time Machine può montare la condivisione per conto suo, in un altro punto: conta quale condivisione è.
    /// Lo stesso server può comparire con nomi diversi (IP, .local, Bonjour), quindi il server non viene
    /// confrontato: basta lo stesso nome di condivisione per proteggerla.
    static func networkProtection(source: String?, destinations: [String]) -> TimeMachineProtection {
        guard !destinations.isEmpty else { return .notProtected }
        guard let share = source.flatMap(shareName) else { return .unknown }
        let shares = destinations.map(shareName)
        if shares.contains(share) { return .protected }
        return shares.contains(nil) ? .unknown : .notProtected
    }

    /// "smb://utente@server/Archivio%20Foto" e "//utente@server/Archivio%20Foto" -> "archivio foto"
    private static func shareName(_ location: String) -> String? {
        guard let start = location.range(of: "//") else { return nil }
        let parts = location[start.upperBound...].split(separator: "/", omittingEmptySubsequences: true)
        guard parts.count >= 2 else { return nil }
        let name = String(parts[1])
        return (name.removingPercentEncoding ?? name).lowercased()
    }

    /// Uno snapshot montato (disk4s1s1, come il volume di avvio) ha il ruolo del suo volume (disk4s1).
    private static func role(of bsdName: String, in roles: [String: APFSVolumeRole]) -> APFSVolumeRole? {
        roles[bsdName] ?? roles[APFSContainerTopologyPolicy.baseVolume(of: bsdName)]
    }

    /// Destinazioni da "tmutil destinationinfo -X".
    /// nil = formato inatteso. Senza destinazioni configurate tmutil restituisce un dizionario vuoto.
    static func timeMachineDestinations(fromPlist data: Data) -> TimeMachineDestinations? {
        guard let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return nil }
        guard let raw = plist["Destinations"] else { return plist.isEmpty ? TimeMachineDestinations() : nil }
        guard let destinations = raw as? [[String: Any]] else { return nil }
        var result = TimeMachineDestinations()
        for destination in destinations {
            if let value = destination["URL"] {
                guard let url = value as? String else { return nil }
                result.networkURLs.append(url)
            } else {
                // Di rete, o di tipo sconosciuto e non montata: senza indirizzo nessuna condivisione è esclusa.
                let kind = destination["Kind"] as? String
                if kind == "Network" || (kind != "Local" && destination["MountPoint"] == nil) { result.networkURLs.append("") }
            }
            // Una destinazione configurata ma non montata non ha MountPoint.
            guard let value = destination["MountPoint"] else { continue }
            guard let mount = value as? String, !mount.isEmpty else { return nil }
            result.mounts.insert(mount)
        }
        return result
    }
}
