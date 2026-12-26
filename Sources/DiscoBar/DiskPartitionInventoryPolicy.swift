import Foundation

/// Interpreta diskutil list -plist. Include partizioni non montate e
/// volumi APFS riportati nella struttura; NON certifica la completezza fisica
/// e non deve essere usato da solo per autorizzare l'espulsione.
struct DiskPartitionInventory: Equatable {
    struct Entry: Equatable {
        enum Kind: String { case partition, apfsVolume }
        let containerID: String
        let id: String
        let kind: Kind
        let mountPoint: String?
    }
    let wholeDisks: [String]
    let entries: [Entry]
}

enum DiskPartitionInventoryPolicy {
    static func parse(_ plist: [String: Any]) -> DiskPartitionInventory? {
        guard let disks = plist["AllDisksAndPartitions"] as? [[String: Any]],
              !disks.isEmpty else { return nil }
        var wholeIDs = Set<String>()
        var entryIDs = Set<String>()
        var entries: [DiskPartitionInventory.Entry] = []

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
                    let mount: String?
                    if let point = row["MountPoint"] {
                        guard let p = point as? String else { return nil }
                        mount = p.isEmpty ? nil : p
                    } else { mount = nil }
                    entries.append(.init(containerID: whole, id: id, kind: kind, mountPoint: mount))
                }
            }
        }
        return DiskPartitionInventory(wholeDisks: wholeIDs.sorted(), entries: entries.sorted { $0.id < $1.id })
    }

    private static func isWholeDisk(_ id: String) -> Bool {
        id.range(of: #"^disk[0-9]+$"#, options: .regularExpression) != nil
    }

    private static func belongsToDisk(_ id: String, _ whole: String) -> Bool {
        guard id.hasPrefix(whole + "s") else { return false }
        let suffix = String(id.dropFirst((whole + "s").count))
        return suffix.range(of: #"^[0-9]+(s[0-9]+)*$"#, options: .regularExpression) != nil
    }
}
