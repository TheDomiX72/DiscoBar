import AppKit

/// macOS non apre due volte la stessa app, ma due copie in cartelle diverse sì, per esempio al login.
/// Resta aperta quella partita per prima.
enum SingleInstance {
    struct Copy: Equatable {
        let pid: pid_t
        let path: String
        let start: TimeInterval
    }

    /// La copia per cui questa deve chiudersi. Tutte le copie arrivano alla stessa conclusione:
    /// a parità di partenza decide il numero del processo.
    static func older(than me: Copy, among others: [Copy]) -> Copy? {
        others.filter { $0.pid != me.pid && ($0.start, $0.pid) < (me.start, me.pid) }
            .min { ($0.start, $0.pid) < ($1.start, $1.pid) }
    }

    static func alreadyOpen() -> Copy? {
        guard let id = Bundle.main.bundleIdentifier, let me = copy(.current) else { return nil }
        return older(than: me, among: NSRunningApplication.runningApplications(withBundleIdentifier: id).compactMap(copy))
    }

    private static func copy(_ app: NSRunningApplication) -> Copy? {
        guard let start = startTime(app.processIdentifier) else { return nil }
        return Copy(pid: app.processIdentifier, path: app.bundleURL?.path ?? "", start: start)
    }

    /// Dal kernel: NSRunningApplication.launchDate può mancare. nil se il processo è già finito.
    static func startTime(_ pid: pid_t) -> TimeInterval? {
        var info = kinfo_proc(), size = MemoryLayout<kinfo_proc>.stride
        var query = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&query, UInt32(query.count), &info, &size, nil, 0) == 0, size > 0 else { return nil }
        let start = info.kp_proc.p_starttime
        return TimeInterval(start.tv_sec) + TimeInterval(start.tv_usec) / 1_000_000
    }
}
