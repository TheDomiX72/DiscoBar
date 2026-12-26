import Foundation

/// Interpreta diskutil list -plist. Include partizioni non montate e
/// volumi APFS riportati nella struttura; NON certifica la completezza fisica
/// e non deve essere usato da solo per autorizzare l'espulsione: EjectionPolicy
/// lo confronta con il registro I/O e con il report APFS.
struct DiskPartitionInventory: Equatable {
    struct Entry: Equatable {
        enum Kind: String { case partition, apfsVolume, wholeDisk }
        let containerID: String
        let id: String
        let kind: Kind
        let mountPoint: String?
        var content: String? = nil      // tipo di partizione, per esempio "Apple_HFS"
        var name: String? = nil
        var uuid: String? = nil
    }
    let wholeDisks: [String]
    let entries: [Entry]
    /// Contenitore APFS -> partizioni su cui si trova.
    var physicalStores: [String: Set<String>] = [:]
}

enum DiskPartitionInventoryPolicy {
    static func parse(_ plist: [String: Any]) -> DiskPartitionInventory? {
        guard let disks = plist["AllDisksAndPartitions"] as? [[String: Any]],
              !disks.isEmpty else { return nil }
        var wholeIDs = Set<String>()
        var entryIDs = Set<String>()
        var entries: [DiskPartitionInventory.Entry] = []
        var physicalStores: [String: Set<String>] = [:]

        func text(_ row: [String: Any], _ key: String) -> String? {
            (row[key] as? String).flatMap { $0.isEmpty ? nil : $0 }
        }
        /// nil = punto di mount di tipo inatteso: l'intero report va scartato.
        func entry(_ row: [String: Any], id: String, whole: String,
                   kind: DiskPartitionInventory.Entry.Kind) -> DiskPartitionInventory.Entry? {
            if let point = row["MountPoint"], !(point is String) { return nil }
            return .init(containerID: whole, id: id, kind: kind, mountPoint: text(row, "MountPoint"),
                         content: text(row, "Content"), name: text(row, "VolumeName"), uuid: text(row, "VolumeUUID"))
        }

        for disk in disks {
            guard let whole = disk["DeviceIdentifier"] as? String,
                  isWholeDisk(whole), wholeIDs.insert(whole).inserted else { return nil }
            for (key, kind) in [("Partitions", DiskPartitionInventory.Entry.Kind.partition),
                                ("APFSVolumes", .apfsVolume)] {
                guard let rawValue = disk[key] else { continue }
                guard let rows = rawValue as? [[String: Any]] else { return nil }
                for row in rows {
                    guard let id = row["DeviceIdentifier"] as? String,
                          belongsToDisk(id, whole), entryIDs.insert(id).inserted else { return nil }
                    guard let entry = entry(row, id: id, whole: whole, kind: kind) else { return nil }
                    entries.append(entry)
                }
            }
            // Volume senza tabella delle partizioni, come molti dischi ottici.
            if ["MountPoint", "VolumeName", "VolumeUUID"].contains(where: { disk[$0] != nil }) {
                guard let entry = entry(disk, id: whole, whole: whole, kind: .wholeDisk) else { return nil }
                entries.append(entry)
            }
            if let rawStores = disk["APFSPhysicalStores"] {
                guard let rows = rawStores as? [[String: Any]], !rows.isEmpty else { return nil }
                let ids = rows.compactMap { $0["DeviceIdentifier"] as? String }
                guard ids.count == rows.count, ids.allSatisfy(APFSPhysicalStorePolicy.isValidBSDIdentifier),
                      Set(ids).count == ids.count else { return nil }
                physicalStores[whole] = Set(ids)
            }
        }
        return DiskPartitionInventory(wholeDisks: wholeIDs.sorted(), entries: entries.sorted { $0.id < $1.id },
                                      physicalStores: physicalStores)
    }

    static func isWholeDisk(_ id: String) -> Bool {
        id.range(of: #"^disk[0-9]+$"#, options: .regularExpression) != nil
    }

    private static func belongsToDisk(_ id: String, _ whole: String) -> Bool {
        guard id.hasPrefix(whole + "s") else { return false }
        let suffix = String(id.dropFirst((whole + "s").count))
        return suffix.range(of: #"^[0-9]+(s[0-9]+)*$"#, options: .regularExpression) != nil
    }
}
