import Foundation
import DiskArbitration
import IOKit

extension DiskProbe {
    /// Letture reali. Nessuna richiede permessi di amministratore.
    static let system = DiskProbe(
        report: { $0.read(timeout: 10) },
        mounts: mountedFileSystems,
        mediaID: mediaID(of:),
        physicalDisks: physicalDisks(of:),
        wholeDisk: wholeDiskFacts(of:),
        hasBackupFolder: hasBackupFolder(at:)
    )

    /// MNT_NOWAIT: dati già in memoria, così una condivisione di rete bloccata non ferma la lettura.
    static func mountedFileSystems() -> [MountedFileSystem] {
        let expected = getfsstat(nil, 0, MNT_NOWAIT)
        guard expected > 0 else { return [] }
        var buffer = Array(repeating: statfs(), count: Int(expected) + 8)
        let count = getfsstat(&buffer, Int32(buffer.count * MemoryLayout<statfs>.stride), MNT_NOWAIT)
        func text<T>(_ field: T) -> String {
            withUnsafeBytes(of: field) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        }
        return buffer.prefix(max(0, Int(count))).map {
            MountedFileSystem(path: text($0.f_mntonname), source: text($0.f_mntfromname),
                              type: text($0.f_fstypename), isLocal: $0.f_flags & UInt32(MNT_LOCAL) != 0)
        }
    }

    static func mediaID(of bsdName: String) -> UInt64? {
        withMedia(bsdName) { service in
            var id: UInt64 = 0
            return IORegistryEntryGetRegistryEntryID(service, &id) == KERN_SUCCESS ? id : nil
        }
    }

    static func physicalDisks(of bsdName: String) -> Set<String> {
        withMedia(bsdName) { service in
            var found = Set<String>()
            collectPhysicalDisks(from: service, lastWholeDisk: nil, into: &found)
            return found
        } ?? []
    }

    /// Risale tutti i genitori: l'ultimo disco intero incontrato su ogni ramo è quello fisico.
    private static func collectPhysicalDisks(from entry: io_registry_entry_t, lastWholeDisk: String?,
                                             into found: inout Set<String>) {
        func property(_ key: String) -> Any? {
            IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
        }
        var last = lastWholeDisk
        if IOObjectConformsTo(entry, "IOMedia") != 0, property("Whole") as? Bool == true,
           let name = property("BSD Name") as? String { last = name }

        var parents: io_iterator_t = 0
        var hasParent = false
        if IORegistryEntryGetParentIterator(entry, kIOServicePlane, &parents) == KERN_SUCCESS {
            defer { IOObjectRelease(parents) }
            while case let parent = IOIteratorNext(parents), parent != 0 {
                hasParent = true
                collectPhysicalDisks(from: parent, lastWholeDisk: last, into: &found)
                IOObjectRelease(parent)
            }
        }
        if !hasParent, let last { found.insert(last) }
    }

    private static func withMedia<T>(_ bsdName: String, _ body: (io_service_t) -> T?) -> T? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOBSDNameMatching(kIOMainPortDefault, 0, bsdName))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        return body(service)
    }

    static func wholeDiskFacts(of bsdName: String) -> WholeDiskFacts? {
        guard let session = DASessionCreate(kCFAllocatorDefault),
              let disk = DADiskCreateFromBSDName(kCFAllocatorDefault, session, bsdName),
              let facts = DADiskCopyDescription(disk) as? [String: Any],
              facts[kDADiskDescriptionMediaWholeKey as String] as? Bool == true else { return nil }
        // Un'immagine disco non ha una posizione fisica: è un'interfaccia virtuale, quindi non interna.
        let isVirtual = facts[kDADiskDescriptionDeviceProtocolKey as String] as? String == "Virtual Interface"
        guard let isInternal = facts[kDADiskDescriptionDeviceInternalKey as String] as? Bool ?? (isVirtual ? false : nil)
        else { return nil }
        let flags = [kDADiskDescriptionMediaRemovableKey, kDADiskDescriptionMediaEjectableKey]
        return WholeDiskFacts(isInternal: isInternal,
                              isRemovable: flags.contains { facts[$0 as String] as? Bool == true })
    }

    /// Cerca solo se la cartella esiste: non la apre e non legge il contenuto del disco.
    static func hasBackupFolder(at mountPath: String) -> Bool? {
        var info = stat()
        if lstat(mountPath + "/Backups.backupdb", &info) == 0 { return true }
        return errno == ENOENT ? false : nil
    }
}
