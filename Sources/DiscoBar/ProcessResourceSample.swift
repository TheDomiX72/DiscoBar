import Foundation

/// Lettura pura del piccolo output prodotto da:
/// /bin/ps -p <PID> -o %cpu= -o rss= -o etime=
/// RSS in KiB, CPU percentuale del processo (non del sistema intero).
struct ProcessResourceSample: Equatable {
    let cpuPercent: Double
    let rssKiB: Int64
    let elapsed: String

    var rssMiB: Double { Double(rssKiB) / 1024.0 }

    static func parse(_ output: String) -> ProcessResourceSample? {
        let fields = output.split(whereSeparator: { $0.isWhitespace })
        guard fields.count == 3,
              let cpu = Double(fields[0].replacingOccurrences(of: ",", with: ".")),
              cpu.isFinite, cpu >= 0,
              let rss = Int64(fields[1]), rss >= 0 else { return nil }
        let elapsed = String(fields[2])
        // etime = mm:ss, hh:mm:ss oppure dd-hh:mm:ss
        guard elapsed.range(of: #"^(?:[0-9]+-)?(?:[0-9]{1,2}:)?[0-9]{2}:[0-9]{2}$"#,
                            options: .regularExpression) != nil else { return nil }
        return ProcessResourceSample(cpuPercent: cpu, rssKiB: rss, elapsed: elapsed)
    }
}
