import Foundation

/// Rapporti di sola lettura di macOS. L'elenco è chiuso di proposito:
/// da qui non può partire un comando che smonta, espelle o modifica un disco.
enum SystemReport: CaseIterable {
    case partitions      // dischi, partizioni e volumi, montati o no
    case apfs            // contenitori APFS, dischi fisici e ruoli
    case timeMachine     // destinazioni Time Machine configurate

    var command: (path: String, arguments: [String]) {
        switch self {
        case .partitions: return ("/usr/sbin/diskutil", ["list", "-plist"])
        case .apfs: return ("/usr/sbin/diskutil", ["apfs", "list", "-plist"])
        case .timeMachine: return ("/usr/bin/tmutil", ["destinationinfo", "-X"])
        }
    }

    /// nil = comando non riuscito o troppo lento. L'output va su file: un pipe pieno bloccherebbe il comando.
    func read(timeout: TimeInterval) -> Data? {
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("discobar-\(UUID().uuidString).plist")
        guard FileManager.default.createFile(atPath: outputURL.path, contents: nil),
              let output = FileHandle(forWritingAtPath: outputURL.path) else { return nil }
        defer {
            try? output.close()
            try? FileManager.default.removeItem(at: outputURL)
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: command.path)
        process.arguments = command.arguments
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        do { try process.run() } catch { return nil }
        guard finished.wait(timeout: .now() + timeout) == .success else {
            if process.isRunning { process.terminate() }
            return nil
        }
        guard process.terminationStatus == 0 else { return nil }
        return try? Data(contentsOf: outputURL)
    }
}
