import Foundation
import DiskArbitration

struct VolumeInfo: Equatable {
    enum Kind: Int { case local, external, network, diskImage, optical }

    let id: String
    let url: URL
    let name: String
    let total: Int64
    let free: Int64
    let kind: Kind
    let isStartup: Bool
    let isReadOnly: Bool
    let isEjectable: Bool
    let timeMachineProtection: TimeMachineProtection
}

extension VolumeInfo {
    /// Riconosciuto con certezza: serve per l'etichetta, non per autorizzare operazioni.
    var isTimeMachine: Bool { timeMachineProtection == .protected }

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
    private var timeMachineMounts: Set<String>?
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

    // MARK: Time Machine (solo su eventi mount/unmount, mai in polling)
    func reloadTimeMachine() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/tmutil")
        p.arguments = ["destinationinfo", "-X"]
        // Use a private temporary file instead of a pipe to avoid stdout buffer deadlocks.
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("discobar-tm-\(UUID().uuidString).plist")
        guard FileManager.default.createFile(atPath: outputURL.path, contents: nil),
              let output = FileHandle(forWritingAtPath: outputURL.path) else {
            timeMachineMounts = nil
            return
        }
        defer {
            try? output.close()
            try? FileManager.default.removeItem(at: outputURL)
        }
        p.standardOutput = output
        p.standardError = FileHandle.nullDevice
        let finished = DispatchSemaphore(value: 0)
        p.terminationHandler = { _ in finished.signal() }
        do { try p.run() } catch { timeMachineMounts = nil; return }
        guard finished.wait(timeout: .now() + 4) == .success else {
            if p.isRunning { p.terminate() }
            // Failure is non-fatal: disk scanning proceeds, but no volume is considered unprotected.
            timeMachineMounts = nil
            return
        }
        guard p.terminationStatus == 0,
              let data = try? Data(contentsOf: outputURL)
        else { timeMachineMounts = nil; return }
        timeMachineMounts = APFSRolePolicy.timeMachineMounts(fromPlist: data)
    }


    // MARK: Ruoli APFS (solo avvio/eventi mount, mai nel polling di 30 secondi)
    /// Legge il solo elenco locale APFS e identifica i volumi Backup / Sidecar.
    /// Timeout finito e output su file per non bloccare sui pipe pieni.
    func reloadAPFSRoles() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/diskutil")
        p.arguments = ["apfs", "list"]
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("discobar-apfs-\(UUID().uuidString).txt")
        guard FileManager.default.createFile(atPath: outputURL.path, contents: nil),
              let output = FileHandle(forWritingAtPath: outputURL.path) else {
            apfsRoles = nil
            return
        }
        defer {
            try? output.close()
            try? FileManager.default.removeItem(at: outputURL)
        }
        p.standardOutput = output
        p.standardError = FileHandle.nullDevice
        let finished = DispatchSemaphore(value: 0)
        p.terminationHandler = { _ in finished.signal() }
        do { try p.run() } catch { apfsRoles = nil; return }
        guard finished.wait(timeout: .now() + 4) == .success else {
            if p.isRunning { p.terminate() }
            apfsRoles = nil
            return
        }
        guard p.terminationStatus == 0,
              let data = try? Data(contentsOf: outputURL),
              let report = String(data: data, encoding: .utf8) else {
            apfsRoles = nil
            return
        }
        apfsRoles = APFSRolePolicy.parse(report)
    }

    // MARK: Scansione
    /// Una sola lettura in corso per volume + timeout globale di 3 s: uno share di rete bloccato
    /// non congela il menu e non accumula thread a ogni ciclo. Per i volumi lenti vale l'ultimo dato noto.
    func scan() -> [VolumeInfo] {
        guard let urls = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: nil, options: [.skipHiddenVolumes]) else { return [] }

        let tm = timeMachineMounts
        let roles = apfsRoles
        let group = DispatchGroup()
        for url in urls {
            guard state.begin(url.path) else { continue }   // lettura precedente ancora pendente
            group.enter()
            readQueue.async { [self] in
                state.finish(url.path, makeInfo(url, timeMachine: tm, apfsRoles: roles))
                group.leave()
            }
        }
        _ = group.wait(timeout: .now() + 3)

        return state.snapshot(paths: urls.map(\.path))
            .sorted { ($0.kind.rawValue, $0.name.lowercased()) < ($1.kind.rawValue, $1.name.lowercased()) }
    }

    private func makeInfo(_ url: URL, timeMachine: Set<String>?, apfsRoles: [String: APFSVolumeRole]?) -> VolumeInfo? {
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

        return VolumeInfo(
            id: v.volumeUUIDString ?? url.path,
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
                fileSystem: desc?[kDADiskDescriptionVolumeKindKey as String] as? String,
                isNetwork: kind == .network,
                destinations: timeMachine,
                roles: apfsRoles
            )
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

    func begin(_ path: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return inFlight.insert(path).inserted
    }

    func finish(_ path: String, _ info: VolumeInfo?) {
        lock.lock(); defer { lock.unlock() }
        inFlight.remove(path)
        cache[path] = info
    }

    func snapshot(paths: [String]) -> [VolumeInfo] {
        lock.lock(); defer { lock.unlock() }
        cache = cache.filter { paths.contains($0.key) }
        return paths.compactMap { cache[$0] }
    }
}
