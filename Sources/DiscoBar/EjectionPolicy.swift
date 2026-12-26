import Foundation

/// Il volume scelto, com'era quando l'utente lo ha visto nel menu.
struct VolumeIdentity: Equatable {
    let mount: MountedFileSystem
    /// nil per i volumi di rete.
    let mediaID: UInt64?

    /// nil se in quel percorso non c'è esattamente un volume, o se il suo dispositivo non è leggibile.
    init?(path: String, mounts: [MountedFileSystem], mediaID: (String) -> UInt64?) {
        let found = mounts.filter { $0.path == path }
        guard found.count == 1 else { return nil }
        mount = found[0]
        self.mediaID = mount.bsdName.flatMap(mediaID)
        if mount.isLocal && self.mediaID == nil { return nil }
    }
}

/// Permesso di espellere un disco o smontare un volume. È l'unica cosa che `Ejector` accetta, e solo
/// EjectionPolicy può crearlo, dopo aver controllato una fotografia completa dei dischi.
struct EjectionPlan: Equatable {
    struct Volume: Equatable {
        let id: String          // BSD, per esempio "disk6s1"
        let name: String
        let isMounted: Bool
        let isAppleBoot: Bool   // partizione di servizio di macOS, di solito "Boot OS X"
    }

    let target: VolumeIdentity
    let name: String
    /// false = si smonta solo il volume scelto (⌥-clic o volume di rete).
    let wholeDisk: Bool
    /// Disco fisico e suo identificativo nel registro I/O; nil per la rete.
    let disk: String?
    let diskID: UInt64?
    /// Gli altri volumi sullo stesso disco, montati o no.
    let otherVolumes: [Volume]

    fileprivate init(target: VolumeIdentity, name: String, wholeDisk: Bool,
                     disk: String?, diskID: UInt64?, otherVolumes: [Volume]) {
        self.target = target
        self.name = name
        self.wholeDisk = wholeDisk
        self.disk = disk
        self.diskID = diskID
        self.otherVolumes = otherVolumes
    }

    /// Quelli da mostrare all'utente. Una partizione Apple_Boot non montata non gli dice nulla, ma resta
    /// in `otherVolumes`: i controlli la vedono come prima.
    var listedVolumes: [Volume] { otherVolumes.filter { $0.isMounted || !$0.isAppleBoot } }

    var needsConfirmation: Bool { wholeDisk && !listedVolumes.isEmpty }
}

/// Perché DiscoBar non espelle. Ogni caso ha una spiegazione in EjectionMessages.swift.
enum EjectionRefusal: Error, Equatable {
    enum Unverified: Equatable {
        case notMounted                 // partizione che potrebbe contenere un backup, ma non è leggibile
        case backupFolderUnreadable
        case unrecognizedRole
        case unrecognizedFormat(String)
    }

    case startupDisk
    case internalDisk
    case timeMachine(volume: String)
    case timeMachineUnreadable
    case unverified(volume: String, Unverified)
    case structureUnreadable
    case multipleDisks
    case duplicateUUID(volume: String)
    case changed
}

/// Decide se un disco si può espellere. Funzione pura sulle letture ricevute: i test usano dati inventati.
/// Regola: ciò che non è dimostrato blocca l'operazione, ma solo sul disco che riguarda.
enum EjectionPolicy {
    static func plan(_ chosen: VolumeIdentity?, onlyThisVolume: Bool,
                     in snapshot: DiskSnapshot) -> Result<EjectionPlan, EjectionRefusal> {
        let probe = snapshot.probe
        guard let chosen,
              let target = VolumeIdentity(path: chosen.mount.path, mounts: snapshot.mounts, mediaID: probe.mediaID),
              target == chosen else { return .failure(.changed) }
        guard target.mount.path != "/" else { return .failure(.startupDisk) }
        guard let destinations = snapshot.destinations else { return .failure(.timeMachineUnreadable) }
        let name = displayName(target.mount.path)

        guard target.mount.isLocal else {
            let protection = APFSRolePolicy.protection(
                mountPath: target.mount.path, bsdName: nil, fileSystem: target.mount.type, isNetwork: true,
                destinations: destinations, roles: nil, networkSource: target.mount.source)
            switch protection {
            case .protected: return .failure(.timeMachine(volume: name))
            case .unknown: return .failure(.timeMachineUnreadable)
            case .notProtected: break
            }
            return authorize(EjectionPlan(target: target, name: name, wholeDisk: false,
                                          disk: nil, diskID: nil, otherVolumes: []),
                             isEjectable: !target.mount.isLocal, isProtected: protection.blocksEjection,
                             identityVerified: target == chosen, inventoryVerified: false)
        }

        // 1. Quale disco fisico: lo dice il registro I/O, non il numero del disco.
        guard let targetID = target.mount.bsdName, let inventory = snapshot.inventory, let links = snapshot.links,
              let startupID = snapshot.mounts.first(where: { $0.path == "/" })?.bsdName
        else { return .failure(.structureUnreadable) }
        let disks = probe.physicalDisks(targetID), startupDisks = probe.physicalDisks(startupID)
        guard !disks.isEmpty, !startupDisks.isEmpty else { return .failure(.structureUnreadable) }
        guard disks.isDisjoint(with: startupDisks) else { return .failure(.startupDisk) }
        for disk in disks {
            guard let facts = probe.wholeDisk(disk) else { return .failure(.structureUnreadable) }
            // Una scheda SD nel lettore interno o un DVD sono supporti rimovibili, non dischi interni.
            if facts.isInternal && !facts.isRemovable { return .failure(.internalDisk) }
        }
        guard disks.count == 1, let disk = disks.first else { return .failure(.multipleDisks) }
        guard let diskID = probe.mediaID(disk) else { return .failure(.structureUnreadable) }

        // 2. Tutto ciò che contiene, montato o no.
        let contents = self.contents(of: disk, inventory: inventory, links: links,
                                     destinations: destinations, snapshot: snapshot)
        let base = APFSContainerTopologyPolicy.baseVolume(of: targetID)
        guard contents.contains(where: { $0.id == targetID || $0.id == base }) else { return .failure(.structureUnreadable) }
        // L'elenco di diskutil deve coincidere con il registro I/O, nei due sensi: ogni volume elencato
        // sta su questo disco e ogni volume montato su questo disco è elencato.
        let known = Set(contents.map(\.id))
        let inventoryIsComplete = contents.allSatisfy { probe.physicalDisks($0.id) == [disk] }
            && snapshot.mounts.compactMap(\.bsdName).allSatisfy {
                known.contains($0) || known.contains(APFSContainerTopologyPolicy.baseVolume(of: $0))
                    || !probe.physicalDisks($0).contains(disk)
            }
        guard inventoryIsComplete else { return .failure(.structureUnreadable) }

        // 3. Time Machine: basta un volume protetto o non verificabile per bloccare tutto il disco.
        if let backup = contents.first(where: { $0.protection == .protected }) {
            return .failure(.timeMachine(volume: backup.name))
        }
        if let unknown = contents.first(where: { $0.protection == .unknown }) {
            return .failure(.unverified(volume: unknown.name, unknown.doubt))
        }

        // 4. Dischi clonati.
        for content in contents where !onlyThisVolume || content.id == targetID || content.id == base {
            if hasDuplicateUUID(content, in: inventory) { return .failure(.duplicateUUID(volume: content.name)) }
        }

        // 5. Barriere finali: rifanno la verifica sui dati, senza dipendere dai passaggi precedenti.
        let isEjectable = disks.allSatisfy { probe.wholeDisk($0).map { !$0.isInternal || $0.isRemovable } ?? false }
        let physical = contents.map {
            PhysicalEjectionVolume(id: $0.id, physicalDiskIDs: probe.physicalDisks($0.id), isLocal: true,
                                   isEjectable: isEjectable, isProtected: $0.protection.blocksEjection)
        } + [PhysicalEjectionVolume(id: "/", physicalDiskIDs: startupDisks, isLocal: true,
                                    isEjectable: false, isProtected: true)]
        let inventoryVerified = PhysicalEjectionPolicy.permitsWholeDiskEject(
            targetID: known.contains(targetID) ? targetID : base, inventory: physical,
            inventoryIsComplete: inventoryIsComplete)
        let others = contents.filter { $0.id != targetID && $0.id != base && $0.isListed }
            .map { EjectionPlan.Volume(id: $0.id, name: $0.name, isMounted: $0.isMounted, isAppleBoot: $0.isAppleBoot) }
        return authorize(EjectionPlan(target: target, name: name, wholeDisk: !onlyThisVolume,
                                      disk: disk, diskID: diskID, otherVolumes: others),
                         isEjectable: isEjectable,
                         isProtected: contents.contains { $0.protection.blocksEjection },
                         identityVerified: target == chosen, inventoryVerified: inventoryVerified)
    }

    /// Controllo rapidissimo da ripetere un istante prima di agire, senza lanciare comandi.
    static func isCurrent(_ plan: EjectionPlan, probe: DiskProbe) -> Bool {
        VolumeIdentity(path: plan.target.mount.path, mounts: probe.mounts(), mediaID: probe.mediaID) == plan.target
            && plan.disk.flatMap(probe.mediaID) == plan.diskID
    }

    /// Volumi rimasti montati dopo che macOS ha risposto senza errori: finché ce ne sono,
    /// non si può dire che il disco è scollegabile.
    static func stillMounted(_ plan: EjectionPlan, probe: DiskProbe) -> [String] {
        let mounts = probe.mounts()
        guard plan.wholeDisk, let disk = plan.disk else {
            return VolumeIdentity(path: plan.target.mount.path, mounts: mounts, mediaID: probe.mediaID) == plan.target
                ? [plan.name] : []
        }
        // Il numero del disco può essere già stato riusato da un altro dispositivo.
        guard probe.mediaID(disk) == plan.diskID else { return [] }
        return mounts.filter { $0.bsdName.map { probe.physicalDisks($0).contains(disk) } ?? false }
            .map { displayName($0.path) }
    }

    // MARK: - Contenuto del disco

    private struct Content {
        let id: String
        let name: String
        let uuid: String?
        let isMounted: Bool
        /// false per partizioni e volumi di servizio non montati: non vanno elencati all'utente.
        let isListed: Bool
        let isAppleBoot: Bool
        let protection: TimeMachineProtection
        let doubt: EjectionRefusal.Unverified
    }

    /// Partizioni non montate in cui macOS non cerca mai un volume HFS+ o APFS (vedi FSMediaTypes
    /// in /System/Library/Filesystems): non possono contenere un backup di Time Machine.
    private static let contentsWithoutBackups: Set<String> = [
        "EFI", "Apple_Boot", "Apple_Free", "Apple_partition_map",
        "Microsoft Basic Data", "Microsoft Reserved", "Windows Recovery",
        "Windows_NTFS", "Windows_FAT_16", "Windows_FAT_32", "DOS_FAT_12", "DOS_FAT_16", "DOS_FAT_16_S", "DOS_FAT_32",
        "Linux", "Linux Native", "Linux Filesystem", "Linux Swap"
    ]

    private static func mayHoldBackup(_ content: String) -> Bool {
        if contentsWithoutBackups.contains(content) { return false }
        // Tracce di un CD: un disco ottico non può essere una destinazione Time Machine.
        if content.hasPrefix("CD_") { return false }
        // Tipi MBR a cui macOS non dà un nome (chiavette avviabili). Quelli di Apple iniziano per 0xA.
        if content.hasPrefix("0x") { return content.uppercased().hasPrefix("0XA") }
        return true
    }

    private static func contents(of disk: String, inventory: DiskPartitionInventory, links: [APFSPhysicalLink],
                                 destinations: TimeMachineDestinations, snapshot: DiskSnapshot) -> [Content] {
        let containers = links.filter { $0.wholeDiskIDs.contains(disk) }
        let stores = Set(containers.flatMap(\.physicalStoreIDs))
        let roles = containers.reduce(into: [String: APFSVolumeRole]()) { $0.merge($1.volumeRoles) { _, new in new } }
        return inventory.entries.compactMap { entry -> Content? in
            guard entry.containerID == disk || containers.contains(where: { $0.containerID == entry.containerID }),
                  !stores.contains(entry.id) else { return nil }   // il contenuto dello store sono i suoi volumi
            let isAPFS = entry.kind == .apfsVolume
            let id = isAPFS ? APFSContainerTopologyPolicy.baseVolume(of: entry.id) : entry.id
            guard id == entry.id else { return nil }                // snapshot: vale il suo volume
            let mount = snapshot.mounts.first {
                guard let source = $0.bsdName else { return false }
                return source == id || (isAPFS && APFSContainerTopologyPolicy.baseVolume(of: source) == id)
            }
            let format = isAPFS ? "apfs" : mount?.type
            var protection: TimeMachineProtection
            var doubt = EjectionRefusal.Unverified.unrecognizedRole
            if let format {
                protection = APFSRolePolicy.protection(
                    mountPath: mount?.path ?? "", bsdName: id, fileSystem: format, isNetwork: false,
                    destinations: destinations, roles: roles,
                    hasBackupFolder: format == "hfs" ? mount.flatMap { snapshot.probe.hasBackupFolder($0.path) } : nil)
                if format == "hfs" { doubt = .backupFolderUnreadable }
                else if !isAPFS { doubt = .unrecognizedFormat(format) }
            } else {
                let content = entry.content ?? ""
                protection = mayHoldBackup(content) ? .unknown : .notProtected
                doubt = content.hasPrefix("Apple_HFS") ? .notMounted : .unrecognizedFormat(content)
            }
            let isService = [.system, .preboot, .recovery, .vm, .otherSystem].contains(roles[id])
                || entry.content == "EFI" || (!isAPFS && entry.name == nil)
            return Content(id: id, name: mount.map { displayName($0.path) } ?? entry.name ?? id,
                           // macOS crea quasi tutte le partizioni EFI con lo stesso UUID: non indica un clone.
                           uuid: entry.content == "EFI" ? nil : entry.uuid,
                           isMounted: mount != nil, isListed: mount != nil || !isService,
                           isAppleBoot: entry.content == "Apple_Boot",
                           protection: protection, doubt: doubt)
        }
    }

    private static func hasDuplicateUUID(_ content: Content, in inventory: DiskPartitionInventory) -> Bool {
        guard let uuid = content.uuid else { return false }
        return inventory.entries.contains {
            $0.uuid == uuid && $0.id != content.id
                && APFSContainerTopologyPolicy.baseVolume(of: $0.id) != content.id
        }
    }

    private static func authorize(_ plan: EjectionPlan, isEjectable: Bool, isProtected: Bool,
                                  identityVerified: Bool, inventoryVerified: Bool) -> Result<EjectionPlan, EjectionRefusal> {
        UnmountAuthorizationPolicy.permitsUnmount(
            isEjectable: isEjectable, isProtected: isProtected, wholeDisk: plan.wholeDisk,
            identityVerified: identityVerified, fullPhysicalInventoryVerified: inventoryVerified
        ) ? .success(plan) : .failure(.structureUnreadable)
    }

    private static func displayName(_ path: String) -> String { (path as NSString).lastPathComponent }
}
