import Foundation
import DiskArbitration

struct VolumeInfo: Equatable {
    enum Kind: Int { case local, external, network, diskImage, optical }

    /// UUID o percorso; per i cloni vedi EjectionSafetyPolicy.rowIDs.
    var id: String
    let uuid: String?
    let url: URL
    let name: String
    let total: Int64
    let free: Int64
    let kind: Kind
    let isStartup: Bool
    let isReadOnly: Bool
    let isEjectable: Bool
    let timeMachineProtection: TimeMachineProtection
    /// Il volume com'era alla lettura: prima di espellere deve essere ancora lo stesso.
    let identity: VolumeIdentity?
}

extension VolumeInfo {
    /// Riconosciuto con certezza: serve per l'etichetta, non per autorizzare operazioni.
    var isTimeMachine: Bool { timeMachineProtection == .protected }

    /// Mostra ⏏. Con uno stato "sconosciuto" il pulsante c'è: la verifica al clic rifiuta e spiega perché.
    var offersEjection: Bool { isEjectable && !isStartup && kind != .local && !isTimeMachine }

    var freeFraction: Double { DiskSpacePolicy.freeFraction(total: total, free: free) }

    var isLow: Bool {
        DiskSpacePolicy.isLow(total: total, free: free,
                              threshold: Settings.lowSpacePercent,
                              eligible: !isReadOnly && (kind == .local || kind == .external))
    }
}

/// Legge i volumi montati. Va usato SOLO dalla coda seriale del chiamante.
final class VolumeScanner {
    private let session = DASessionCreate(kCFAllocatorDefault)
    private let daLock = NSLock()
    // nil = mai letto o lettura fallita: i volumi interessati risultano "sconosciuti".
    private var destinations: TimeMachineDestinations?
    private var apfsRoles: [String: APFSVolumeRole]?
    private let state = ScanState()
    private let readQueue = DispatchQueue(label: "discobar.read", qos: .utility, attributes: .concurrent)

    private static let keys: [URLResourceKey] = [
        .volumeNameKey, .volumeLocalizedNameKey, .volumeTotalCapacityKey,
        .volumeAvailableCapacityKey, .volumeAvailableCapacityForImportantUsageKey,
        .volumeIsLocalKey, .volumeIsInternalKey, .volumeIsEjectableKey,
        .volumeIsRemovableKey, .volumeIsReadOnlyKey, .volumeIsRootFileSystemKey,
        .volumeUUIDStringKey
    ]

    // MARK: Time Machine e ruoli APFS (solo su eventi mount/unmount, mai in polling)
    /// Se una lettura fallisce la scansione prosegue, ma nessun volume interessato risulta "non protetto".
    func reloadTimeMachine() {
        destinations = SystemReport.timeMachine.read(timeout: 4)
            .flatMap(APFSRolePolicy.timeMachineDestinations(fromPlist:))
        state.forgetBackupFolders()
    }

    func reloadAPFSRoles() {
        apfsRoles = SystemReport.apfs.read(timeout: 4)
            .flatMap { try? PropertyListSerialization.propertyList(from: $0, format: nil) as? [String: Any] }
            .flatMap(APFSContainerTopologyPolicy.parse(plist:))?
            .reduce(into: [:]) { $0.merge($1.volumeRoles) { _, new in new } }
    }

    // MARK: Scansione
    /// Una sola lettura in corso per volume + timeout globale di 3 s: uno share di rete bloccato
    /// non congela il menu e non accumula thread a ogni ciclo. Per i volumi lenti vale l'ultimo dato noto.
    func scan() -> [VolumeInfo] {
        guard let urls = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: nil, options: [.skipHiddenVolumes]) else { return [] }

        let destinations = destinations
        let roles = apfsRoles
        let mounts = DiskProbe.mountedFileSystems()
        let group = DispatchGroup()
        for url in urls {
            guard state.begin(url.path) else { continue }   // lettura precedente ancora pendente
            group.enter()
            readQueue.async { [self] in
                state.finish(url.path, makeInfo(url, mounts: mounts, destinations: destinations, apfsRoles: roles))
                group.leave()
            }
        }
        _ = group.wait(timeout: .now() + 3)

        var volumes = state.snapshot(paths: urls.map(\.path))
        for (index, id) in EjectionSafetyPolicy.rowIDs(volumes.map { ($0.uuid, $0.url.path) }).enumerated() {
            volumes[index].id = id
        }
        return volumes.sorted { ($0.kind.rawValue, $0.name.lowercased()) < ($1.kind.rawValue, $1.name.lowercased()) }
    }

    private func makeInfo(_ url: URL, mounts: [MountedFileSystem], destinations: TimeMachineDestinations?,
                          apfsRoles: [String: APFSVolumeRole]?) -> VolumeInfo? {
        guard let v = try? url.resourceValues(forKeys: Set(Self.keys)) else { return nil }
        let total = Int64(v.volumeTotalCapacity ?? 0)
        guard total > 0 else { return nil }

        // "ForImportantUsage" include lo spazio purgeable: stesso valore del Finder.
        let important = v.volumeAvailableCapacityForImportantUsage ?? 0
        let reportedFree = important > 0 ? important : Int64(v.volumeAvailableCapacity ?? 0)
        let free = DiskSpacePolicy.availableBytes(total: total, reportedFree: reportedFree)

        let isLocal = v.volumeIsLocal ?? true
        let isInternal = v.volumeIsInternal ?? false
        let isRoot = v.volumeIsRootFileSystem ?? false
        let removable = (v.volumeIsEjectable ?? false) || (v.volumeIsRemovable ?? false)

        var kind: VolumeInfo.Kind
        if !isLocal { kind = .network }
        else if isRoot || (isInternal && !removable) { kind = .local }
        else { kind = .external }

        let metadata = isLocal ? diskMetadata(of: url) : nil
        let desc = metadata?.description
        if let desc {
            if (desc[kDADiskDescriptionDeviceProtocolKey as String] as? String) == "Virtual Interface" {
                kind = .diskImage
            } else if let media = desc[kDADiskDescriptionMediaKindKey as String] as? String,
                      media.contains("CD") || media.contains("DVD") || media.contains("BD") {
                kind = .optical
            }
        }

        let daEjectable = (desc?[kDADiskDescriptionMediaEjectableKey as String] as? Bool) ?? false

        let identity = VolumeIdentity(path: url.path, mounts: mounts, mediaID: DiskProbe.mediaID)
        let fileSystem = desc?[kDADiskDescriptionVolumeKindKey as String] as? String

        return VolumeInfo(
            id: v.volumeUUIDString ?? url.path,
            uuid: v.volumeUUIDString,
            url: url,
            name: v.volumeLocalizedName ?? v.volumeName ?? url.lastPathComponent,
            total: total,
            free: free,
            kind: kind,
            isStartup: isRoot,
            isReadOnly: v.volumeIsReadOnly ?? false,
            // Esterni, di rete, immagini disco e ottici sono sempre espellibili: i flag di volume da soli
            // risultano falsi su molti dischi USB. Il disco interno resta escluso.
            isEjectable: !isRoot && (kind != .local || removable || daEjectable),
            timeMachineProtection: APFSRolePolicy.protection(
                mountPath: url.path,
                bsdName: metadata?.bsdName,
                fileSystem: fileSystem,
                isNetwork: kind == .network,
                destinations: destinations,
                roles: apfsRoles,
                hasBackupFolder: fileSystem == "hfs" ? state.backupFolder(at: url.path, mediaID: identity?.mediaID) : nil,
                networkSource: identity?.mount.source
            ),
            identity: identity
        )
    }

    private struct DiskMetadata {
        let description: [String: Any]?
        let bsdName: String?
    }

    private func diskMetadata(of url: URL) -> DiskMetadata? {
        daLock.lock(); defer { daLock.unlock() }
        guard let session,
              let disk = DADiskCreateFromVolumePath(kCFAllocatorDefault, session, url as CFURL)
        else { return nil }
        let bsdName = DADiskGetBSDName(disk).map { String(cString: $0) }
        return DiskMetadata(description: DADiskCopyDescription(disk) as? [String: Any],
                            bsdName: bsdName)
    }
}

/// Stato condiviso tra le letture parallele (tutto sotto lock).
private final class ScanState: @unchecked Sendable {
    private let lock = NSLock()
    private var cache: [String: VolumeInfo] = [:]
    private var inFlight = Set<String>()
    private var backupFolders: [UInt64: Bool] = [:]

    func begin(_ path: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return inFlight.insert(path).inserted
    }

    func finish(_ path: String, _ info: VolumeInfo?) {
        lock.lock(); defer { lock.unlock() }
        inFlight.remove(path)
        cache[path] = info
    }

    /// Una sola ricerca per ogni volume HFS+ montato: ripeterla ogni 30 s potrebbe tenere sveglio il disco.
    /// Al clic su ⏏ la ricerca viene comunque rifatta.
    func backupFolder(at path: String, mediaID: UInt64?) -> Bool? {
        guard let mediaID else { return nil }
        lock.lock()
        let known = backupFolders[mediaID]
        lock.unlock()
        if let known { return known }
        let found = DiskProbe.hasBackupFolder(at: path)
        lock.lock(); defer { lock.unlock() }
        backupFolders[mediaID] = found
        return found
    }

    func forgetBackupFolders() {
        lock.lock(); defer { lock.unlock() }
        backupFolders.removeAll()
    }

    func snapshot(paths: [String]) -> [VolumeInfo] {
        lock.lock(); defer { lock.unlock() }
        cache = cache.filter { paths.contains($0.key) }
        return paths.compactMap { cache[$0] }
    }
}
