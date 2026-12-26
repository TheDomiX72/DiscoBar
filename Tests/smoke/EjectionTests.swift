import Foundation

// Un Mac inventato: nessun comando viene eseguito e nessun disco reale viene letto o toccato.
// Ejector+System.swift, l'unico file che smonta, non è compilato in questi test.
private struct FakeVolume {
    var id: String, name: String?, uuid: String? = nil
    var roles: Any = [String]()
    var mount: String? = nil
}

private struct FakePartition {
    var id: String, content: String, name: String? = nil, uuid: String? = nil
    var mount: String? = nil, type = ""
}

private struct FakeDisk {
    var id: String
    var isInternal = false, isRemovable = false
    var partitions: [FakePartition] = []
    /// Contenitori APFS: disco sintetizzato, partizioni su cui si trova, volumi.
    var containers: [(id: String, stores: [String], volumes: [FakeVolume])] = []
}

private final class FakeMac {
    static let efiUUID = "EFI"

    var disks: [FakeDisk]
    var network: [MountedFileSystem] = []
    var destinations: [String: Any] = [:]
    var failing: Set<String> = []                       // report che non rispondono
    var overrides: [String: Any] = [:]                  // report sostituiti
    var extraMounts: [MountedFileSystem] = []
    var parents: [String: Set<String>] = [:]            // registro I/O, dove differisce da diskutil
    var mediaIDs: [String: UInt64] = [:]
    var backupFolders: [String: Bool?] = [:]
    var mountReads = 0
    var onMountRead: ((FakeMac, Int) -> Void)?

    init(_ external: FakeDisk...) {
        disks = [FakeDisk(id: "disk0", isInternal: true,
                          partitions: [.init(id: "disk0s2", content: "Apple_APFS"), .init(id: "disk0s3", content: "Apple_APFS")],
                          containers: [("disk4", ["disk0s2"], [.init(id: "disk4s1", name: "Macintosh HD", uuid: "SYS", roles: ["System"]),
                                                               .init(id: "disk4s1s1", name: "Macintosh HD", uuid: "SNAP", mount: "/"),
                                                               .init(id: "disk4s5", name: "Data", uuid: "DATA", roles: ["Data"], mount: "/System/Volumes/Data")]),
                                       ("disk3", ["disk0s3"], [.init(id: "disk3s1", name: "Interno", uuid: "INT", mount: "/Volumes/Interno")])])]
            + external
    }

    var mounts: [MountedFileSystem] {
        disks.flatMap { disk in
            disk.partitions.compactMap { p in p.mount.map { MountedFileSystem(path: $0, source: "/dev/" + p.id, type: p.type, isLocal: true) } }
                + disk.containers.flatMap(\.volumes).compactMap { v in
                    v.mount.map { MountedFileSystem(path: $0, source: "/dev/" + v.id, type: "apfs", isLocal: true) } }
        } + network + extraMounts
    }

    private func plist(_ report: SystemReport) -> Any {
        switch report {
        case .timeMachine: return destinations
        case .partitions:
            return ["AllDisksAndPartitions": disks.flatMap { disk -> [[String: Any]] in
                func row(_ id: String, _ name: String?, _ uuid: String?, _ mount: String?, _ content: String? = nil) -> [String: Any] {
                    ["DeviceIdentifier": id, "VolumeName": name, "VolumeUUID": uuid, "MountPoint": mount, "Content": content].compactMapValues { $0 }
                }
                var whole: [String: Any] = ["DeviceIdentifier": disk.id, "Content": "GUID_partition_scheme"]
                if let single = disk.partitions.first(where: { $0.id == disk.id }) {    // volume senza partizioni
                    whole = row(disk.id, single.name, single.uuid, single.mount, single.content)
                } else {
                    whole["Partitions"] = disk.partitions.map { row($0.id, $0.name, $0.uuid, $0.mount, $0.content) }
                }
                return [whole] + disk.containers.map { c in
                    ["DeviceIdentifier": c.id, "APFSPhysicalStores": c.stores.map { ["DeviceIdentifier": $0] },
                     "APFSVolumes": c.volumes.map { row($0.id, $0.name, $0.uuid, $0.mount) }]
                }
            }]
        case .apfs:
            return ["Containers": disks.flatMap(\.containers).map { c -> [String: Any] in
                ["ContainerReference": c.id, "PhysicalStores": c.stores.map { ["DeviceIdentifier": $0] },
                 "Volumes": c.volumes.filter { $0.id.filter { $0 == "s" }.count == 2 }   // "disk4s1", non lo snapshot
                    .map { ["DeviceIdentifier": $0.id, "Roles": $0.roles] }]
            }]
        }
    }

    private func parent(_ id: String) -> Set<String> {
        if let known = parents[id] { return known }
        let disk = disks.first { d in
            d.id == id || d.partitions.contains { $0.id == id } || d.containers.contains { $0.id == id || $0.volumes.contains { $0.id == id } }
        }
        return disk.map { [$0.id] } ?? []
    }

    var probe: DiskProbe {
        DiskProbe(
            report: { [self] report in
                let key = "\(report)"
                if failing.contains(key) { return nil }
                return try? PropertyListSerialization.data(fromPropertyList: overrides[key] ?? plist(report), format: .xml, options: 0)
            },
            mounts: { [self] in
                mountReads += 1
                onMountRead?(self, mountReads)
                return mounts
            },
            mediaID: { [self] id in mediaIDs[id] ?? (parent(id).isEmpty ? nil : UInt64(1000 + id.utf8.reduce(0) { $0 * 7 + Int($1) })) },
            physicalDisks: { [self] in parent($0) },
            wholeDisk: { [self] id in disks.first { $0.id == id }.map { WholeDiskFacts(isInternal: $0.isInternal, isRemovable: $0.isRemovable) } },
            hasBackupFolder: { [self] in backupFolders[$0] ?? false }
        )
    }

    func identity(_ path: String) -> VolumeIdentity? { VolumeIdentity(path: path, mounts: mounts, mediaID: probe.mediaID) }

    func plan(_ path: String, only: Bool = false) -> Result<EjectionPlan, EjectionRefusal> {
        EjectionPolicy.plan(identity(path), onlyThisVolume: only, in: DiskSnapshot(probe))
    }
    func refusal(_ path: String, only: Bool = false) -> EjectionRefusal? {
        if case .failure(let refusal) = plan(path, only: only) { return refusal }
        return nil
    }
    func allows(_ path: String, only: Bool = false) -> Bool { refusal(path, only: only) == nil }
}

private let efi = { (disk: String) in FakePartition(id: disk + "s1", content: "EFI", name: "EFI", uuid: FakeMac.efiUUID) }

/// Disco USB con un contenitore APFS.
private func usb(_ volumes: FakeVolume..., disk id: String = "disk5", container: String = "disk6", extra: [FakePartition] = []) -> FakeDisk {
    FakeDisk(id: id, partitions: [efi(id), .init(id: id + "s2", content: "Apple_APFS")] + extra,
             containers: [(container, [id + "s2"], volumes)])
}
/// Disco USB con una sola partizione non APFS.
private func plain(_ content: String, _ type: String, disk id: String = "disk5", name: String = "Foto", uuid: String? = "FOTO", mounted: Bool = true) -> FakeDisk {
    FakeDisk(id: id, partitions: [efi(id), .init(id: id + "s2", content: content, name: name, uuid: uuid,
                                                 mount: mounted ? "/Volumes/" + name : nil, type: type)])
}
private let foto = FakeVolume(id: "disk6s1", name: "Foto", uuid: "FOTO", mount: "/Volumes/Foto")
private let backup = FakeVolume(id: "disk6s2", name: "Backup", uuid: "TM", roles: ["Backup"], mount: "/Volumes/Backup")
private func share(_ source: String, at path: String = "/Volumes/Condivisa") -> MountedFileSystem {
    MountedFileSystem(path: path, source: source, type: "smbfs", isLocal: false)
}
private func edited<T>(_ value: T, _ change: (inout T) -> Void) -> T { var copy = value; change(&copy); return copy }

// MARK: - Decisione

private func testAllowed() {
    let mac = FakeMac(usb(foto))
    if case .success(let plan) = mac.plan("/Volumes/Foto") {
        check(plan.wholeDisk && plan.disk == "disk5" && plan.name == "Foto" && plan.otherVolumes.isEmpty && !plan.needsConfirmation,
              "eject external disk: whole physical disk, no confirmation")
    } else { check(false, "eject external disk allowed") }
    if case .success(let plan) = mac.plan("/Volumes/Foto", only: true) {
        check(!plan.wholeDisk && !plan.needsConfirmation, "eject option-click unmounts one volume")
    } else { check(false, "eject option-click allowed") }

    check(FakeMac(plain("Microsoft Basic Data", "exfat")).allows("/Volumes/Foto"), "eject exFAT stick allowed")
    check(FakeMac(plain("Windows_NTFS", "ntfs")).allows("/Volumes/Foto"), "eject NTFS disk allowed")
    check(FakeMac(FakeDisk(id: "disk7", partitions: [.init(id: "disk7s1", content: "Apple_HFS", name: "App", mount: "/Volumes/App", type: "hfs")]))
        .allows("/Volumes/App"), "eject HFS+ disk image allowed")
    check(FakeMac(FakeDisk(id: "disk7", isInternal: true, isRemovable: true,
                           partitions: [.init(id: "disk7", content: "CD_DA", name: "Film", mount: "/Volumes/Film", type: "udf")]))
        .allows("/Volumes/Film"), "eject optical disc in internal drive allowed")
    check(FakeMac(FakeDisk(id: "disk7", isInternal: true, isRemovable: true,
                           partitions: [.init(id: "disk7s1", content: "Windows_FAT_32", name: "SD", mount: "/Volumes/SD", type: "msdos")]))
        .allows("/Volumes/SD"), "eject SD card in internal reader allowed")
    // Un contenitore APFS senza tabella delle partizioni, come in alcune immagini disco.
    check(FakeMac(FakeDisk(id: "disk7", containers: [("disk8", ["disk7"], [.init(id: "disk8s1", name: "Img", mount: "/Volumes/Img")])]))
        .allows("/Volumes/Img"), "eject APFS image without partition map allowed")
    let locked = FakeMac(usb(foto, .init(id: "disk6s3", name: "Segreto", uuid: "S")))
    if case .success(let plan) = locked.plan("/Volumes/Foto") {
        check(plan.needsConfirmation && plan.confirmationDetails.contains("Segreto") && plan.otherVolumes.map(\.isMounted) == [false],
              "eject lists unmounted sibling")
    } else { check(false, "eject unmounted sibling allowed") }
}

/// "Boot OS X": non si mostra se non è montata, ma i controlli devono continuare a vederla.
private func testAppleBoot() {
    let boot = FakePartition(id: "disk5s3", content: "Apple_Boot", name: "Boot OS X", uuid: "BOOT")
    func disk(_ boot: FakePartition, and others: FakePartition...) -> FakeMac {
        let card = plain("Linux Filesystem", "ext4")
        return FakeMac(edited(card) { $0.partitions += [boot] + others })
    }
    func plan(_ mac: FakeMac) -> EjectionPlan? { if case .success(let plan) = mac.plan("/Volumes/Foto") { return plan } else { return nil } }

    let alone = plan(disk(boot))
    check(alone?.needsConfirmation == false && alone?.diskSummary == "Foto", "eject unmounted Apple_Boot alone: no confirmation, not listed")
    check(alone?.wholeDisk == true && alone?.otherVolumes.map(\.id) == ["disk5s3"], "eject unmounted Apple_Boot still part of the plan")

    let data = FakePartition(id: "disk5s4", content: "Microsoft Basic Data", name: "Musica", uuid: "M")
    let both = plan(disk(boot, and: data))
    check(both?.needsConfirmation == true && both?.confirmationDetails.contains("Musica") == true
        && both?.confirmationDetails.contains("Boot OS X") == false, "eject confirmation lists the other volume, not Apple_Boot")
    check(both?.diskSummary.contains("Boot OS X") == false && both?.diskSummary.hasPrefix("Foto, Musica") == true, "eject all does not list Apple_Boot")

    let mounted = edited(boot) { $0.mount = "/Volumes/Boot OS X"; $0.type = "hfs" }
    let shown = plan(disk(mounted))
    check(shown?.needsConfirmation == true && shown?.confirmationDetails.contains("Boot OS X") == true, "eject mounted Apple_Boot listed")
    check(plan(disk(edited(boot) { $0.content = "Windows_NTFS" }))?.needsConfirmation == true, "eject other unmounted partitions still listed")

    // Gli stessi rifiuti di prima.
    let backup = disk(mounted)
    backup.backupFolders["/Volumes/Boot OS X"] = true
    check(backup.refusal("/Volumes/Foto") == .timeMachine(volume: "Boot OS X"), "eject Apple_Boot with a backup folder blocks the disk")
    let clone = disk(boot)
    clone.disks.append(FakeDisk(id: "disk7", partitions: [edited(boot) { $0.id = "disk7s1" }]))
    check(clone.refusal("/Volumes/Foto") == .duplicateUUID(volume: "Boot OS X"), "eject cloned Apple_Boot blocks the disk")
    let mismatch = disk(boot)
    mismatch.parents["disk5s3"] = ["disk9"]
    check(mismatch.refusal("/Volumes/Foto") == .structureUnreadable, "eject Apple_Boot on another disk in the I/O Registry blocks")
}

private func testAlwaysBlocked() {
    let mac = FakeMac(FakeDisk(id: "disk9", isInternal: true, partitions: [.init(id: "disk9s1", content: "Apple_HFS", name: "Bay", mount: "/Volumes/Bay", type: "hfs")]))
    check(mac.refusal("/") == .startupDisk, "eject startup volume blocked")
    check(mac.refusal("/Volumes/Interno") == .startupDisk && mac.refusal("/Volumes/Interno", only: true) == .startupDisk,
          "eject volume sharing the startup disk blocked")
    check(mac.refusal("/Volumes/Bay") == .internalDisk && mac.refusal("/Volumes/Bay", only: true) == .internalDisk, "eject second internal disk blocked")

    // Mac avviato da un disco esterno.
    let external = FakeMac(usb(foto, .init(id: "disk6s4", name: "Sistema", roles: ["System"], mount: "/")))
    external.disks[0].containers[0].volumes[1].mount = nil
    check(external.refusal("/Volumes/Foto") == .startupDisk, "eject external startup disk blocked")
    check(external.refusal("/Volumes/Interno") == .internalDisk, "eject internal disk blocked when started from external")
}

private func testTimeMachine() {
    let blocked = EjectionRefusal.timeMachine(volume: "Backup")
    let mac = FakeMac(usb(foto, backup))
    check(mac.refusal("/Volumes/Backup") == blocked, "eject Time Machine volume blocked")
    check(mac.refusal("/Volumes/Foto") == blocked, "eject sibling of Time Machine blocked")
    check(mac.refusal("/Volumes/Foto", only: true) == blocked, "eject option-click on Time Machine disk blocked")
    let hidden = FakeMac(usb(foto, edited(backup) { $0.mount = nil }))
    check(hidden.refusal("/Volumes/Foto") == blocked, "eject unmounted Time Machine sibling blocked")
    let sidecar = FakeMac(usb(foto, edited(backup) { $0.mount = nil; $0.roles = ["Sidecar"] }))
    check(sidecar.refusal("/Volumes/Foto") == blocked, "eject Sidecar sibling blocked")
    let second = FakeMac(edited(usb(foto)) {
        $0.partitions.append(.init(id: "disk5s3", content: "Apple_APFS"))
        $0.containers.append(("disk7", ["disk5s3"], [.init(id: "disk7s1", name: "Backup", roles: ["Backup"])]))
    })
    check(second.refusal("/Volumes/Foto") == blocked, "eject Time Machine in another container blocked")
    let snapshot = FakeMac(usb(foto, edited(backup) { $0.mount = nil },
                               .init(id: "disk6s2s1", name: "Backup", mount: "/Volumes/.timemachine/x/Backup")))
    check(snapshot.refusal("/Volumes/Foto") == blocked, "eject mounted Time Machine snapshot blocked")

    // HFS+
    let hfs = FakeMac(plain("Apple_HFS", "hfs"))
    check(hfs.allows("/Volumes/Foto"), "eject ordinary HFS+ disk allowed")
    hfs.backupFolders["/Volumes/Foto"] = true
    check(hfs.refusal("/Volumes/Foto") == .timeMachine(volume: "Foto"), "eject HFS+ with backup folder blocked")
    hfs.backupFolders.updateValue(nil, forKey: "/Volumes/Foto")
    check(hfs.refusal("/Volumes/Foto") == .unverified(volume: "Foto", .backupFolderUnreadable), "eject unreadable HFS+ blocked")
    hfs.backupFolders = [:]
    hfs.destinations = ["Destinations": [["Kind": "Local", "MountPoint": "/Volumes/Foto"]]]
    check(hfs.refusal("/Volumes/Foto") == .timeMachine(volume: "Foto"), "eject new HFS+ destination blocked")
    let unmounted = FakeMac(usb(foto, extra: [.init(id: "disk5s3", content: "Apple_HFS", name: "Vecchio")]))
    check(unmounted.refusal("/Volumes/Foto") == .unverified(volume: "Vecchio", .notMounted), "eject unmounted HFS+ sibling blocked")

    // Partizioni che non possono contenere un backup: non bloccano.
    let boot = FakeMac(usb(foto, extra: [.init(id: "disk5s3", content: "Microsoft Reserved"), .init(id: "disk5s4", content: "Microsoft Basic Data", name: "WIN"),
                                         .init(id: "disk5s5", content: "Linux Filesystem"), .init(id: "disk5s6", content: "Apple_Boot", name: "Recovery HD")]))
    check(boot.allows("/Volumes/Foto"), "eject unmounted Windows and Linux partitions do not block")
    check(FakeMac(FakeDisk(id: "disk7", isInternal: true, isRemovable: true,
                           partitions: [.init(id: "disk7s1", content: "CD_DA", name: "Brani", mount: "/Volumes/Brani", type: "cddafs"),
                                        .init(id: "disk7s2", content: "CD_DA"), .init(id: "disk7s3", content: "CD_ROM_Mode_1")]))
        .allows("/Volumes/Brani"), "eject audio CD allowed")
    func bootable(_ type: String) -> FakeMac {
        FakeMac(FakeDisk(id: "disk7", partitions: [.init(id: "disk7s1", content: "DOS_FAT_32", name: "LIVE", mount: "/Volumes/LIVE", type: "msdos"),
                                                   .init(id: "disk7s2", content: type)]))
    }
    check(bootable("0xEF").allows("/Volumes/LIVE"), "eject bootable stick with unnamed MBR partition allowed")
    check(["0xAF", "0xab", "", "tipo-mai-visto"].allSatisfy { !bootable($0).allows("/Volumes/LIVE") },
          "eject unnamed Apple, empty and unknown partition types blocked")
    // Un altro macOS su disco esterno: i suoi volumi di servizio non bloccano e non vanno elencati.
    let other = FakeMac(usb(foto, .init(id: "disk6s3", name: "Preboot", roles: ["Preboot"]), .init(id: "disk6s4", name: "Update", roles: ["Update"]),
                            .init(id: "disk6s5", name: "Macintosh HD - Dati", roles: ["Data"])))
    if case .success(let plan) = other.plan("/Volumes/Foto") {
        check(plan.otherVolumes.map(\.name) == ["Macintosh HD - Dati"], "eject external macOS lists only user volumes")
    } else { check(false, "eject external macOS allowed") }

    // Stato non verificabile.
    check(FakeMac(usb(foto, .init(id: "disk6s3", name: "X", roles: ["Nuovo"]))).refusal("/Volumes/Foto") == .unverified(volume: "X", .unrecognizedRole),
          "eject unknown role blocked")
    check(FakeMac(usb(foto, .init(id: "disk6s3", name: "X", roles: 7))).refusal("/Volumes/Foto") == .unverified(volume: "X", .unrecognizedRole),
          "eject unreadable role blocked")
    check(FakeMac(plain("Apple_Xsan", "acfs")).refusal("/Volumes/Foto") == .unverified(volume: "Foto", .unrecognizedFormat("acfs")),
          "eject Xsan volume blocked with its name")
    check(FakeMac(plain("Windows_NTFS", "")).refusal("/Volumes/Foto") == .unverified(volume: "Foto", .unrecognizedFormat("")),
          "eject volume without a readable format blocked")
    // Altri formati montati: Time Machine non può usarli, qualunque sia il tipo della partizione.
    let thirdParty = FakeMac(plain("Windows_NTFS", "ufsd_NTFS"))
    check(thirdParty.allows("/Volumes/Foto") && FakeMac(plain("Linux Filesystem", "ext4")).allows("/Volumes/Foto")
        && FakeMac(plain("tipo-mai-visto", "ext4")).allows("/Volumes/Foto"), "eject third-party NTFS and ext4 allowed")
    thirdParty.destinations = ["Destinations": [["Kind": "Local", "MountPoint": "/Volumes/Foto"]]]
    check(thirdParty.refusal("/Volumes/Foto") == .timeMachine(volume: "Foto"), "eject third-party format listed by tmutil blocked")
    thirdParty.failing = ["timeMachine"]
    check(thirdParty.refusal("/Volumes/Foto") == .timeMachineUnreadable, "eject third-party format blocked when tmutil fails")
    check(FakeMac(plain("tipo-mai-visto", "ext4", disk: "disk7", name: "Altro", uuid: "A", mounted: false), usb(foto)).allows("/Volumes/Foto")
        && FakeMac(usb(foto, extra: [.init(id: "disk5s3", content: "tipo-mai-visto", name: "Altro", mount: "/Volumes/Altro", type: "ext4")])).allows("/Volumes/Foto")
        && !FakeMac(usb(foto, extra: [.init(id: "disk5s3", content: "tipo-mai-visto", name: "Altro")])).allows("/Volumes/Foto"),
          "eject unknown partition type blocks its own disk only while not mounted")
    check(FakeMac(usb(foto, extra: [.init(id: "disk5s3", content: "Apple_CoreStorage")])).refusal("/Volumes/Foto")
        == .unverified(volume: "disk5s3", .unrecognizedFormat("Apple_CoreStorage")), "eject unknown partition type blocked")
}

private func testNetwork() {
    let mac = FakeMac()
    mac.network = [share("//nas.local/Condivisa%20Casa")]
    if case .success(let plan) = mac.plan("/Volumes/Condivisa") {
        check(!plan.wholeDisk && plan.disk == nil, "eject network volume is a plain unmount")
    } else { check(false, "eject network volume allowed") }
    func destination(_ url: String?) -> [String: Any] {
        ["Destinations": [["Kind": "Network", "URL": url].compactMapValues { $0 }]]
    }
    mac.destinations = destination("smb://altro-nome/condivisa%20casa")
    check(mac.refusal("/Volumes/Condivisa") == .timeMachine(volume: "Condivisa"), "eject unmounted network destination blocked (S7)")
    mac.destinations = destination("smb://nas.local/Backup")
    check(mac.allows("/Volumes/Condivisa"), "eject other share allowed with a network destination")
    mac.destinations = destination(nil)
    check(mac.refusal("/Volumes/Condivisa") == .timeMachineUnreadable, "eject network destination without address blocked")
    mac.destinations = [:]
    mac.failing = ["timeMachine"]
    check(mac.refusal("/Volumes/Condivisa") == .timeMachineUnreadable, "eject network blocked when tmutil fails")
    mac.failing = ["partitions", "apfs"]
    check(mac.allows("/Volumes/Condivisa"), "eject network does not depend on diskutil")
}

private func testUnreadable() {
    for (report, expected) in [("partitions", EjectionRefusal.structureUnreadable), ("apfs", .structureUnreadable), ("timeMachine", .timeMachineUnreadable)] {
        let mac = FakeMac(usb(foto))
        mac.failing = [report]
        check(mac.refusal("/Volumes/Foto") == expected && mac.refusal("/Volumes/Foto", only: true) == expected, "eject blocked when \(report) times out")
        mac.failing = []
        for wrong in [["x"] as Any, ["Altro": 1], ["Destinations": 3, "Containers": 3, "AllDisksAndPartitions": 3]] {
            mac.overrides = [report: wrong]
            check(mac.refusal("/Volumes/Foto") == expected, "eject blocked when \(report) has an unexpected format")
        }
    }
    // I due report di diskutil non concordano.
    let orphan = FakeMac(usb(foto, extra: [.init(id: "disk5s3", content: "Apple_APFS")]))
    check(orphan.refusal("/Volumes/Foto") == .unverified(volume: "disk5s3", .unrecognizedFormat("Apple_APFS")), "eject APFS partition without container blocked")
    let differs = FakeMac(usb(foto))
    differs.overrides = ["apfs": ["Containers": [["ContainerReference": "disk6", "PhysicalStores": [["DeviceIdentifier": "disk5s2"]],
                                                  "Volumes": [["DeviceIdentifier": "disk6s9", "Roles": [String]()]]]]]]
    check(!differs.allows("/Volumes/Foto"), "eject contradictory APFS reports blocked")
    // Il backup compare solo nel report APFS: l'elenco delle partizioni è incompleto.
    differs.overrides = ["apfs": ["Containers": [["ContainerReference": "disk6", "PhysicalStores": [["DeviceIdentifier": "disk5s2"]],
                                                  "Volumes": [["DeviceIdentifier": "disk6s1", "Roles": [String]()],
                                                              ["DeviceIdentifier": "disk6s2", "Roles": ["Backup"]]]]]]]
    check(!differs.allows("/Volumes/Foto"), "eject backup volume listed by one report only blocked")
    let unlisted = FakeMac(usb(foto))
    unlisted.extraMounts = [.init(path: "/Volumes/Nuovo", source: "/dev/disk5s9", type: "hfs", isLocal: true)]
    unlisted.parents["disk5s9"] = ["disk5"]
    check(unlisted.refusal("/Volumes/Foto") == .structureUnreadable, "eject mounted volume missing from diskutil blocked")

    // Il registro I/O non conferma il disco.
    let silent = FakeMac(usb(foto)); silent.parents["disk6s1"] = []
    silent.mediaIDs["disk6s1"] = 5
    check(silent.refusal("/Volumes/Foto") == .structureUnreadable, "eject blocked without a physical disk")
    let raid = FakeMac(usb(foto), usb(.init(id: "disk8s1", name: "B", mount: "/Volumes/B"), disk: "disk7", container: "disk8"))
    raid.parents["disk6s1"] = ["disk5", "disk7"]
    check(raid.refusal("/Volumes/Foto") == .multipleDisks, "eject volume on several disks blocked")
    let elsewhere = FakeMac(usb(foto, .init(id: "disk6s3", name: "X"))); elsewhere.parents["disk6s3"] = ["disk0"]
    check(elsewhere.refusal("/Volumes/Foto") == .structureUnreadable, "eject contradictory physical disk blocked")

    // I problemi di un altro disco non bloccano questo.
    let noisy = FakeMac(usb(foto), plain("Apple_HFS", "hfs", disk: "disk7", name: "Smontato", uuid: "Z", mounted: false),
                        usb(.init(id: "disk9s1", name: "Strano", roles: ["Nuovo"], mount: "/Volumes/Strano"), disk: "disk8", container: "disk9"),
                        FakeDisk(id: "disk10", partitions: [.init(id: "disk10s2", content: "Apple_APFS")]),
                        usb(.init(id: "disk12s1", name: "Backup", uuid: "T2", roles: ["Backup"], mount: "/Volumes/Backup"), disk: "disk11", container: "disk12"))
    check(noisy.allows("/Volumes/Foto"), "eject not blocked by problems on other disks")
    check(!noisy.allows("/Volumes/Strano") && !noisy.allows("/Volumes/Backup"), "eject other disks keep their own refusal")
}

private func testIdentity() {
    let mac = FakeMac(usb(foto))
    let seen = mac.identity("/Volumes/Foto")
    func refusal() -> EjectionRefusal? {
        if case .failure(let r) = EjectionPolicy.plan(seen, onlyThisVolume: false, in: DiskSnapshot(mac.probe)) { return r }
        return nil
    }
    check(seen != nil && refusal() == nil, "eject same disk recognized")
    mac.mediaIDs["disk6s1"] = 77
    check(refusal() == .changed, "eject replaced disk with same name, path and number blocked")
    mac.mediaIDs = [:]
    mac.disks[1].containers[0].volumes[0].mount = nil
    check(refusal() == .changed, "eject missing volume blocked")
    mac.extraMounts = [.init(path: "/Volumes/Foto", source: "/dev/disk3s1", type: "apfs", isLocal: true)]
    check(refusal() == .changed, "eject reused path blocked")
    mac.disks[1].containers[0].volumes[0].mount = "/Volumes/Foto"
    check(refusal() == .changed && mac.identity("/Volumes/Foto") == nil, "eject two volumes on one path blocked")
    check(mac.refusal("/Volumes/Mai") == .changed, "eject volume without identity blocked")
}

private func testDuplicates() {
    let clone = FakeVolume(id: "disk8s1", name: "Foto", uuid: "FOTO", mount: "/Volumes/Foto 1")
    let expected = EjectionRefusal.duplicateUUID(volume: "Foto")
    let mac = FakeMac(usb(foto), usb(clone, disk: "disk7", container: "disk8"))
    check(mac.refusal("/Volumes/Foto") == expected && mac.refusal("/Volumes/Foto", only: true) == expected, "eject clone blocked")
    check(mac.refusal("/Volumes/Foto 1") == .duplicateUUID(volume: "Foto 1"), "eject other clone blocked")
    let hidden = FakeMac(usb(foto), usb(edited(clone) { $0.mount = nil }, disk: "disk7", container: "disk8"))
    check(hidden.refusal("/Volumes/Foto") == expected, "eject unmounted clone blocked")
    let sibling = FakeMac(usb(edited(foto) { $0.uuid = "UNICO" }, .init(id: "disk6s3", name: "Copia", uuid: "FOTO")), usb(clone, disk: "disk7", container: "disk8"))
    check(sibling.refusal("/Volumes/Foto") == .duplicateUUID(volume: "Copia"), "eject cloned sibling blocked")
    check(sibling.allows("/Volumes/Foto", only: true), "eject option-click ignores a cloned sibling")
    check(FakeMac(usb(foto), usb(edited(clone) { $0.uuid = "ALTRO" }, disk: "disk7", container: "disk8")).allows("/Volumes/Foto"),
          "eject equal EFI identifiers do not block")
    check(EjectionSafetyPolicy.rowIDs([("A", "/1"), ("A", "/2"), ("B", "/3"), (nil, "/4")]) == ["A|/1", "A|/2", "B", "/4"], "eject rows of clones stay distinct")
}

// MARK: - Esecuzione

private struct BusyError: LocalizedError { var errorDescription: String? { "in uso" } }

private final class Recorder {
    var calls: [(path: String, options: FileManager.UnmountOptions)] = []
    let queue = DispatchQueue(label: "test.callback")

    /// Pianifica, applica `change`, esegue. Restituisce l'esito e le chiamate di smontaggio ricevute.
    func run(_ mac: FakeMac, _ path: String = "/Volumes/Foto", only: Bool = false, change: () -> Void = {},
             unmount: @escaping (FakeMac) -> Error? = { $0.disks.remove(at: 1); return nil }) -> EjectionOutcome? {
        calls = []
        guard case .success(let plan) = mac.plan(path, only: only) else { return nil }
        change()
        let ejector = Ejector(probe: mac.probe, callbackQueue: queue) { url, options, completion in
            self.calls.append((url.path, options))
            completion(unmount(mac))
        }
        let done = DispatchSemaphore(value: 0)
        var outcome: EjectionOutcome?
        ejector.perform(plan) { outcome = $0; done.signal() }
        check(done.wait(timeout: .now() + 5) == .success, "eject always reports an outcome")
        return outcome
    }
}

private extension EjectionOutcome {
    var isDone: Bool { if case .done = self { return true } else { return false } }
    var isFailure: Bool { if case .failed = self { return true } else { return false } }
    var refusal: EjectionRefusal? { if case .refused(let r) = self { return r } else { return nil } }
    var remaining: [String]? { if case .incomplete(let names) = self { return names } else { return nil } }
}

private func testEjector() {
    let recorder = Recorder()
    var outcome = recorder.run(FakeMac(usb(foto)))
    check(outcome?.isDone == true && recorder.calls.map(\.path) == ["/Volumes/Foto"], "ejector ejects once")
    check(recorder.calls.first?.options == [.withoutUI, .allPartitionsAndEjectDisk], "ejector whole disk options")
    outcome = recorder.run(FakeMac(usb(foto)), only: true, unmount: { $0.disks[1].containers[0].volumes[0].mount = nil; return nil })
    check(outcome?.isDone == true && recorder.calls.first?.options == [.withoutUI], "ejector single volume options")

    outcome = recorder.run(FakeMac(usb(foto)), unmount: { _ in BusyError() })
    check(outcome?.isFailure == true && recorder.calls.count == 1, "ejector busy disk: error, no retry")

    var mac = FakeMac(usb(foto, .init(id: "disk6s3", name: "Altro", mount: "/Volumes/Altro")))
    outcome = recorder.run(mac, unmount: { $0.disks[1].containers[0].volumes[0].mount = nil; return nil })
    check(outcome?.remaining == ["Altro"], "ejector reports volumes left mounted")
    mac = FakeMac(usb(foto))
    outcome = recorder.run(mac, only: true, unmount: { _ in nil })
    check(outcome?.remaining == ["Foto"], "ejector reports a volume that did not unmount")
    mac = FakeMac(usb(foto))
    outcome = recorder.run(mac, unmount: { $0.disks[1] = usb(.init(id: "disk6s1", name: "Nuovo", mount: "/Volumes/Nuovo")); $0.mediaIDs["disk5"] = 9; return nil })
    check(outcome?.isDone == true, "ejector ignores a new disk that reuses the number")

    // Cambiamenti tra la conferma e l'azione: macOS non deve ricevere alcuna richiesta.
    func refused(_ name: String, _ expected: EjectionRefusal, _ disk: FakeDisk = usb(foto), only: Bool = false, _ change: @escaping (FakeMac) -> Void) {
        let mac = FakeMac(disk)
        let outcome = recorder.run(mac, only: only, change: { change(mac) })
        check(outcome?.refusal == expected && recorder.calls.isEmpty, "ejector \(name)")
    }
    refused("disk replaced", .changed) { $0.mediaIDs["disk6s1"] = 7 }
    refused("physical disk replaced", .changed) { $0.mediaIDs["disk5"] = 7 }
    refused("disk removed", .changed) { $0.disks.remove(at: 1) }
    refused("new volume after confirmation", .changed) { $0.disks[1].containers[0].volumes.append(.init(id: "disk6s3", name: "Nuovo")) }
    refused("backup appeared after confirmation", .timeMachine(volume: "Backup")) { $0.disks[1].containers[0].volumes.append(backup) }
    refused("backup appeared before option-click", .timeMachine(volume: "Backup"), only: true) { $0.disks[1].containers[0].volumes.append(backup) }
    refused("clone connected after confirmation", .duplicateUUID(volume: "Foto")) {
        $0.disks.append(usb(.init(id: "disk8s1", name: "Clone", uuid: "FOTO"), disk: "disk7", container: "disk8"))
    }
    refused("Apple_Boot appeared after confirmation", .changed) {
        $0.disks[1].partitions.append(.init(id: "disk5s3", content: "Apple_Boot", name: "Boot OS X"))
    }
    refused("tmutil timeout", .timeMachineUnreadable) { $0.failing = ["timeMachine"] }
    refused("diskutil timeout", .structureUnreadable) { $0.failing = ["partitions"] }
    // Dopo la fotografia, un istante prima dell'azione.
    refused("disk replaced at the last moment", .changed) { mac in
        let read = mac.mountReads
        mac.onMountRead = { mac, count in if count == read + 2 { mac.mediaIDs["disk6s1"] = 7 } }
    }
}

private func testEjectAll() {
    let mac = FakeMac(usb(foto, .init(id: "disk6s3", name: "Altro", uuid: "A", mount: "/Volumes/Altro")),
                      plain("Microsoft Basic Data", "exfat", disk: "disk7", name: "Chiavetta", uuid: "C"),
                      usb(.init(id: "disk9s1", name: "Musica", uuid: "M", mount: "/Volumes/Musica"),
                          .init(id: "disk9s2", name: "Backup", uuid: "T", roles: ["Backup"]), disk: "disk8", container: "disk9"))
    let ejector = Ejector(probe: mac.probe, callbackQueue: DispatchQueue(label: "test.all")) { _, _, _ in fatalError("solo verifica") }
    let done = DispatchSemaphore(value: 0)
    var plans: [EjectionPlan] = [], skipped: [(name: String, refusal: EjectionRefusal)] = []
    ejector.plans(["Chiavetta", "Foto", "Altro", "Musica"].map { ($0, mac.identity("/Volumes/" + $0)) }) { plans = $0; skipped = $1; done.signal() }
    check(done.wait(timeout: .now() + 5) == .success, "eject all answers")
    check(plans.map(\.disk) == ["disk7", "disk5"], "eject all: one plan per physical disk, in order")
    check(plans.map(\.diskSummary) == ["Chiavetta", "Foto, Altro"], "eject all lists every volume")
    check(skipped.map(\.name) == ["Musica"] && skipped.first?.refusal == .timeMachine(volume: "Backup"), "eject all skips protected disks with the reason")
}

private func testBusyMessage() {
    let key = NSFileManagerUnmountDissentingProcessIdentifierErrorKey
    func text(_ code: Int, domain: String = NSCocoaErrorDomain, _ info: [String: Any] = [:]) -> String {
        EjectionFailure.explanation(NSError(domain: domain, code: code, userInfo: info)) { $0 == 42 ? "Anteprima" : nil }
    }
    let hint = tr("Un programma potrebbe avere ancora un file aperto: chiudilo e riprova.",
                  "An app may still have a file open: close it and try again.")
    let busy = NSFileManagerUnmountBusyError
    check(text(busy).contains(hint), "busy disk without a process: hint")
    check(text(busy, [key: 7]).contains(hint), "busy disk with a process that is not an app: hint")
    check(text(busy, [key: 42]).contains("Anteprima") && !text(busy, [key: 42]).contains(hint), "busy disk with a known app: its name, no hint")
    check(!text(NSFileManagerUnmountUnknownError).contains(hint) && !text(NSFileManagerUnmountUnknownError, [key: 7]).contains(hint),
          "other unmount error: no hint")
    check(!text(busy, domain: NSPOSIXErrorDomain).contains(hint), "same code in another domain: no hint")
    check([text(busy), text(busy, [key: 42]), text(NSFileManagerUnmountUnknownError)].allSatisfy {
        $0.hasSuffix(tr("Non scollegare il disco. DiscoBar non forza mai l'espulsione.", "Do not disconnect the disk. DiscoBar never forces an ejection."))
    }, "every error says not to disconnect the disk")
}

private func testMessagesAndCommands() {
    let all: [EjectionRefusal] = [.startupDisk, .internalDisk, .timeMachine(volume: "V"), .timeMachineUnreadable, .unverified(volume: "V", .notMounted),
                                  .unverified(volume: "V", .backupFolderUnreadable), .unverified(volume: "V", .unrecognizedRole),
                                  .unverified(volume: "V", .unrecognizedFormat("xyz")), .structureUnreadable, .multipleDisks, .duplicateUUID(volume: "V"), .changed]
    check(Set(all.map(\.explanation)).count == all.count && all.allSatisfy { !$0.explanation.isEmpty }, "eject every refusal has its own explanation")
    check(EjectionRefusal.unverified(volume: "V", .unrecognizedFormat("xyz")).explanation.contains("xyz"), "eject unknown format is named")
    check(SystemReport.allCases.map { ([$0.command.path] + $0.command.arguments).joined(separator: " ") }
        == ["/usr/sbin/diskutil list -plist", "/usr/sbin/diskutil apfs list -plist", "/usr/bin/tmutil destinationinfo -X"], "eject reports are read-only commands")
    check(MountedFileSystem(path: "/Volumes/X", source: "/dev/disk6s1", type: "apfs", isLocal: true).bsdName == "disk6s1"
        && MountedFileSystem(path: "/Volumes/X", source: "/dev/../disk6s1", type: "apfs", isLocal: true).bsdName == nil
        && share("//b/c").bsdName == nil, "eject device name parsing")
}

func runEjectionTests() {
    testAllowed()
    testAppleBoot()
    testAlwaysBlocked()
    testTimeMachine()
    testNetwork()
    testUnreadable()
    testIdentity()
    testDuplicates()
    testEjector()
    testEjectAll()
    testBusyMessage()
    testMessagesAndCommands()
}
