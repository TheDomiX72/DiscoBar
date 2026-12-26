import Foundation

/// Un file system montato, come lo riporta il kernel.
struct MountedFileSystem: Equatable {
    let path: String
    let source: String      // "/dev/disk6s1" oppure "//utente@server/condivisione"
    let type: String        // "apfs", "hfs", "exfat", "smbfs"…
    let isLocal: Bool

    /// "disk6s1" per un volume su disco, nil per la rete.
    var bsdName: String? {
        guard isLocal, source.hasPrefix("/dev/") else { return nil }
        let name = String(source.dropFirst("/dev/".count))
        return APFSPhysicalStorePolicy.isValidBSDIdentifier(name) ? name : nil
    }
}

/// Ciò che Disk Arbitration dice di un disco intero.
struct WholeDiskFacts: Equatable {
    let isInternal: Bool
    let isRemovable: Bool   // per esempio una scheda SD nel lettore interno
}

/// Le uniche letture su cui si basa un'espulsione. Nessuna modifica i dischi.
/// Nei test vengono sostituite con dati inventati.
struct DiskProbe {
    var report: (SystemReport) -> Data?
    var mounts: () -> [MountedFileSystem]
    /// Identificativo del dispositivo nel registro I/O: cambia a ogni collegamento e non viene riusato
    /// fino al riavvio. Distingue anche due dischi clonati.
    var mediaID: (_ bsdName: String) -> UInt64?
    /// Dischi fisici che contengono il volume, risalendo il registro I/O: una prova indipendente da diskutil.
    var physicalDisks: (_ bsdName: String) -> Set<String>
    var wholeDisk: (_ bsdName: String) -> WholeDiskFacts?
    /// true/false = c'è o non c'è un backup HFS+ nel volume; nil = non verificabile.
    var hasBackupFolder: (_ mountPath: String) -> Bool?
}

/// Fotografia dei dischi in un preciso momento. Un valore nil significa "non leggibile", mai "assente".
struct DiskSnapshot {
    let inventory: DiskPartitionInventory?
    let links: [APFSPhysicalLink]?
    let destinations: TimeMachineDestinations?
    let mounts: [MountedFileSystem]
    let probe: DiskProbe

    /// Prima i comandi, che sono lenti, poi i mount: i dati più recenti sono quelli più vicini all'azione.
    init(_ probe: DiskProbe) {
        func plist(_ report: SystemReport) -> [String: Any]? {
            probe.report(report).flatMap {
                try? PropertyListSerialization.propertyList(from: $0, format: nil) as? [String: Any]
            }
        }
        let inventory = plist(.partitions).flatMap(DiskPartitionInventoryPolicy.parse)
        self.inventory = inventory
        links = plist(.apfs).flatMap(APFSContainerTopologyPolicy.parse(plist:)).flatMap { groups in
            inventory.map { APFSContainerTopologyPolicy.resolve(groups, inventory: $0) }
        }
        destinations = probe.report(.timeMachine).flatMap(APFSRolePolicy.timeMachineDestinations(fromPlist:))
        mounts = probe.mounts()
        self.probe = probe
    }
}
