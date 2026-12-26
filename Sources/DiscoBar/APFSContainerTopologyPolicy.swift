import Foundation

/// Mappa APFS: container sintetizzato -> physical store -> disco hardware.
/// Da sola NON certifica tutte le partizioni e NON autorizza alcuna espulsione:
/// EjectionPolicy la confronta con l'inventario delle partizioni e con il registro I/O.
struct APFSContainerTopology: Equatable {
    let containerID: String
    let physicalStoreIDs: Set<String>
    let volumeRoles: [String: APFSVolumeRole]
}

struct APFSPhysicalLink: Equatable {
    let containerID: String
    let physicalStoreIDs: Set<String>
    let wholeDiskIDs: Set<String>
    let volumeRoles: [String: APFSVolumeRole]

    /// Conclusione prudente per DIAGNOSTICA, non un permesso di espulsione.
    /// Anche ruoli nuovi/sconosciuti devono essere trattati come protetti.
    var hasProtectedRole: Bool {
        volumeRoles.values.contains { $0 != .noSpecificRole }
    }
}

enum APFSContainerTopologyPolicy {
    /// Interpreta soltanto le tre righe strutturali di diskutil apfs list.
    /// Ogni elemento senza prova di physical store e inaccettabile.
    static func parse(_ report: String) -> [APFSContainerTopology]? {
        let containerPattern = #"^[\s|]*APFS Container Reference:\s+(disk[0-9]+)\s*$"#
        let storePattern = #"^[\s|]*APFS Physical Store Disk:\s+(disk[0-9]+s[0-9]+)\s*$"#
        let volumePattern = #"^[\s|]*APFS Volume Disk \(Role\):\s+(disk[0-9]+(?:s[0-9]+)+)\s+\(([^()]*)\)\s*$"#
        guard let containerRegex = try? NSRegularExpression(pattern: containerPattern),
              let storeRegex = try? NSRegularExpression(pattern: storePattern),
              let volumeRegex = try? NSRegularExpression(pattern: volumePattern)
        else { return nil }

        struct Mutable {
            let id: String
            var stores = Set<String>()
            var roles: [String: APFSVolumeRole] = [:]
        }
        var groups: [Mutable] = []
        var allStores = Set<String>()
        var allVolumes = Set<String>()
        var allContainers = Set<String>()

        func capture(_ regex: NSRegularExpression, _ text: String) -> [String]? {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            guard let match = regex.firstMatch(in: text, range: range),
                  match.range == range else { return nil }
            var values: [String] = []
            for index in 1..<match.numberOfRanges {
                guard let r = Range(match.range(at: index), in: text) else { return nil }
                values.append(String(text[r]))
            }
            return values
        }

        for line in report.split(separator: "\n", omittingEmptySubsequences: false) {
            let text = String(line)
            if text.contains("APFS Container Reference:") {
                guard let values = capture(containerRegex, text),
                      let id = values.first, allContainers.insert(id).inserted else { return nil }
                groups.append(Mutable(id: id))
            } else if text.contains("APFS Physical Store Disk:") {
                guard let values = capture(storeRegex, text),
                      let store = values.first, !groups.isEmpty,
                      allStores.insert(store).inserted else { return nil }
                groups[groups.count - 1].stores.insert(store)
            } else if text.contains("APFS Volume Disk (Role):") {
                guard let values = capture(volumeRegex, text), values.count == 2,
                      !groups.isEmpty, allVolumes.insert(values[0]).inserted,
                      values[0].hasPrefix(groups[groups.count - 1].id + "s")
                else { return nil }
                groups[groups.count - 1].roles[values[0]] = APFSVolumeRole(label: values[1])
            }
        }

        guard !groups.isEmpty, groups.allSatisfy({ !$0.stores.isEmpty }) else { return nil }
        return groups.map {
            APFSContainerTopology(containerID: $0.id,
                                  physicalStoreIDs: $0.stores,
                                  volumeRoles: $0.roles)
        }.sorted { $0.containerID < $1.containerID }
    }

    /// Interpreta "diskutil apfs list -plist". nil = formato inatteso.
    /// Se è illeggibile solo il ruolo di un volume, quel volume è .unknown e gli altri restano validi.
    static func parse(plist: [String: Any]) -> [APFSContainerTopology]? {
        guard let containers = plist["Containers"] as? [[String: Any]] else { return nil }
        var seen = Set<String>()
        func identifier(_ row: [String: Any], _ key: String = "DeviceIdentifier") -> String? {
            guard let id = row[key] as? String, APFSPhysicalStorePolicy.isValidBSDIdentifier(id),
                  seen.insert(id).inserted else { return nil }
            return id
        }
        var groups: [APFSContainerTopology] = []
        for container in containers {
            guard let id = identifier(container, "ContainerReference"), DiskPartitionInventoryPolicy.isWholeDisk(id),
                  let storeRows = container["PhysicalStores"] as? [[String: Any]], !storeRows.isEmpty,
                  let volumeRows = container["Volumes"] as? [[String: Any]] else { return nil }
            let stores = storeRows.compactMap { identifier($0) }
            guard stores.count == storeRows.count else { return nil }
            var roles: [String: APFSVolumeRole] = [:]
            for row in volumeRows {
                guard let volume = identifier(row), volume.hasPrefix(id + "s") else { return nil }
                roles[volume] = APFSVolumeRole(plistValue: row["Roles"])
            }
            groups.append(APFSContainerTopology(containerID: id, physicalStoreIDs: Set(stores), volumeRoles: roles))
        }
        return groups.sorted { $0.containerID < $1.containerID }
    }

    /// Collega i container ai dischi fisici usando l'inventario delle partizioni.
    /// Un container che i due report descrivono in modo diverso viene omesso, non indovinato:
    /// la sua partizione resta senza collegamento e blocca soltanto il disco che la contiene.
    static func resolve(_ groups: [APFSContainerTopology],
                        inventory: DiskPartitionInventory) -> [APFSPhysicalLink] {
        groups.compactMap { group in
            let listed = inventory.entries.filter { $0.containerID == group.containerID && $0.kind == .apfsVolume }
            guard inventory.physicalStores[group.containerID] == group.physicalStoreIDs,
                  Set(listed.map { baseVolume(of: $0.id) }) == Set(group.volumeRoles.keys) else { return nil }
            var disks = Set<String>()
            for store in group.physicalStoreIDs {
                if let partition = inventory.entries.first(where: { $0.id == store && $0.kind == .partition }) {
                    disks.insert(partition.containerID)
                } else if inventory.wholeDisks.contains(store) {
                    disks.insert(store)     // container su un disco senza partizioni
                } else { return nil }
            }
            return APFSPhysicalLink(containerID: group.containerID, physicalStoreIDs: group.physicalStoreIDs,
                                    wholeDiskIDs: disks, volumeRoles: group.volumeRoles)
        }
    }

    /// Uno snapshot montato (disk4s1s1, come il volume di avvio) appartiene al volume disk4s1.
    static func baseVolume(of id: String) -> String {
        guard let range = id.range(of: #"^disk[0-9]+s[0-9]+(?=s[0-9]+$)"#, options: .regularExpression) else { return id }
        return String(id[range])
    }

    /// Correlazione stretta: il physical store deve esistere nell'inventario
    /// come partizione del parent verificato con "Part of Whole".
    /// Anche i volumi APFS con ruolo devono comparire nel container sintetizzato.
    /// Un report parziale o contraddittorio restituisce nil, non inventa dischi.
    static func resolve(
        _ groups: [APFSContainerTopology],
        inventory: DiskPartitionInventory,
        diskutilInfoByStore: [String: String]
    ) -> [APFSPhysicalLink]? {
        guard !groups.isEmpty else { return nil }
        var links: [APFSPhysicalLink] = []
        var seenContainers = Set<String>()
        for group in groups {
            guard seenContainers.insert(group.containerID).inserted,
                  inventory.wholeDisks.contains(group.containerID),
                  !group.physicalStoreIDs.isEmpty else { return nil }
            var disks = Set<String>()
            for store in group.physicalStoreIDs {
                guard let text = diskutilInfoByStore[store],
                      let parent = PhysicalStoreParentPolicy.wholeDisk(forStore: store,
                                                                        diskutilInfo: text),
                      inventory.wholeDisks.contains(parent),
                      inventory.entries.contains(where: {
                          $0.containerID == parent && $0.id == store && $0.kind == .partition
                      }) else { return nil }
                disks.insert(parent)
            }
            for id in group.volumeRoles.keys {
                guard inventory.entries.contains(where: {
                    $0.containerID == group.containerID &&
                    $0.id == id && $0.kind == .apfsVolume
                }) else { return nil }
            }
            links.append(APFSPhysicalLink(containerID: group.containerID,
                                          physicalStoreIDs: group.physicalStoreIDs,
                                          wholeDiskIDs: disks,
                                          volumeRoles: group.volumeRoles))
        }
        return links.sorted { $0.containerID < $1.containerID }
    }
    
    /// Diagnostica aggregata per hardware: un container privo di ruoli specifici
    /// NON rende sicuro il disco se un suo sibling condivide lo stesso parent
    /// e contiene System/Backup/Recovery o un ruolo ancora sconosciuto.
    /// Non è un'autorizzazione allo smontaggio.
    static func protectedWholeDiskIDs(in links: [APFSPhysicalLink]) -> Set<String> {
        var protected = Set<String>()
        for link in links where link.hasProtectedRole {
            protected.formUnion(link.wholeDiskIDs)
        }
        return protected
    }

    /// Indica quali root ID dell'inventario NON sono stati collegati ai container
    /// presenti nel report APFS. Questi ID possono essere dischi fisici,
    /// dispositivi di servizio o container sintetizzati: nessuna classificazione
    /// in assenza di ulteriori evidenze.
    static func unresolvedRootIDs(inventory: DiskPartitionInventory,
                                  links: [APFSPhysicalLink]) -> [String] {
        let covered = Set(links.flatMap { [$0.containerID] + Array($0.wholeDiskIDs) })
        return inventory.wholeDisks.filter { !covered.contains($0) }.sorted()
    }

    /// Partizioni riportate da diskutil list ma non dimostrate physical store
    /// dei container APFS attualmente parsati. Potrebbero essere EFI/Recovery,
    /// APFS non presenti nel report o altri formati: non attribuire un ruolo.
    static func unlinkedPartitionIDs(inventory: DiskPartitionInventory,
                                     links: [APFSPhysicalLink]) -> [String] {
        let stores = Set(links.flatMap(\.physicalStoreIDs))
        return inventory.entries
            .filter { $0.kind == .partition && !stores.contains($0.id) }
            .map(\.id).sorted()
    }

    /// Riconoscimento solo positivo, su questo snapshot; non dimostra che un
    /// disco di backup storico sia scollegato, vuoto o guasto.
    static func containsBackupRole(in links: [APFSPhysicalLink]) -> Bool {
        links.contains { $0.volumeRoles.values.contains { $0.isTimeMachineRelated } }
    }

}
