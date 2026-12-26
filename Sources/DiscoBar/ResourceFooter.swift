import AppKit
import Foundation

/// Piè di pagina non interattivo del menu DiscoBar.
/// Niente seconda finestra né pulsanti: i valori sono disponibili appena
/// si apre il menu e non interferiscono con la selezione dei dischi.
final class ResourceFooterView: NSView {
    static let footerSize = NSSize(width: 360, height: 54)

    private let heading = NSTextField(labelWithString: "")
    private let cpuLabel = NSTextField(labelWithString: "CPU —")
    private let memoryLabel = NSTextField(labelWithString: "RAM —")
    private let uptimeLabel = NSTextField(labelWithString: "ATT. —")

    override init(frame frameRect: NSRect) {
        super.init(frame: NSRect(origin: .zero, size: Self.footerSize))

        heading.stringValue = tr("RISORSE · DISCOBAR", "RESOURCES · DISCOBAR")
        // Stessa tipografia delle intestazioni del menu (MenuController.header).
        heading.font = .systemFont(ofSize: 11, weight: .semibold)
        heading.textColor = .secondaryLabelColor
        heading.frame = NSRect(x: 22, y: 34, width: 320, height: 16)
        addSubview(heading)

        for label in [cpuLabel, memoryLabel, uptimeLabel] {
            // Stesso font e dimensione dei valori principali delle righe disco.
            label.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
            label.textColor = .labelColor
            label.cell?.lineBreakMode = .byTruncatingTail
            addSubview(label)
        }
        // Tre colonne: a sinistra, centrata e a destra. I tre campi
        // mantengono il proprio allineamento anche quando i numeri cambiano.
        cpuLabel.alignment = .left
        memoryLabel.alignment = .center
        uptimeLabel.alignment = .right
        cpuLabel.frame = NSRect(x: 22, y: 9, width: 94, height: 20)
        memoryLabel.frame = NSRect(x: 117, y: 9, width: 130, height: 20)
        uptimeLabel.frame = NSRect(x: 251, y: 9, width: 97, height: 20)
        cpuLabel.toolTip = tr("CPU del solo processo DiscoBar", "DiscoBar process CPU")
        memoryLabel.toolTip = tr("Memoria residente (RSS) di DiscoBar", "DiscoBar resident memory (RSS)")
        uptimeLabel.toolTip = tr("Tempo di attività del processo DiscoBar", "DiscoBar process uptime")
        uptimeLabel.stringValue = tr("ATT. —", "UP —")
        showUnavailable()

        toolTip = tr(
            "Solo processo DiscoBar. CPU: attenzione ≥60% e critico ≥100%, per 3 campioni consecutivi. RAM RSS: attenzione ≥256 MiB, critico ≥512 MiB. Soglie indicative, non stato di salute del Mac.",
            "DiscoBar process only. CPU warning ≥60% and critical ≥100% for 3 consecutive samples. RSS warning ≥256 MiB, critical ≥512 MiB. Diagnostic thresholds, not Mac health."
        )
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non supportato") }

    func showUnavailable() {
        cpuLabel.stringValue = "CPU —"
        memoryLabel.stringValue = "RAM —"
        uptimeLabel.stringValue = tr("ATT. —", "UP —")
        for label in [cpuLabel, memoryLabel, uptimeLabel] {
            label.textColor = .secondaryLabelColor
        }
    }

    func update(sample: ProcessResourceSample, health: ResourceHealth) {
        let formatter = NumberFormatter()
        formatter.locale = Locale.current
        formatter.minimumFractionDigits = 1
        formatter.maximumFractionDigits = 1
        formatter.numberStyle = .decimal
        let cpu = formatter.string(from: NSNumber(value: sample.cpuPercent)) ?? "—"
        let memory = formatter.string(from: NSNumber(value: sample.rssMiB)) ?? "—"
        cpuLabel.stringValue = "CPU " + health.cpu.symbol + cpu + "%"
        memoryLabel.stringValue = "RAM " + health.memory.symbol + memory + " MiB"
        uptimeLabel.stringValue = tr("ATT. ", "UP ") + sample.elapsed
        cpuLabel.textColor = Self.color(for: health.cpu)
        memoryLabel.textColor = Self.color(for: health.memory)
        uptimeLabel.textColor = .secondaryLabelColor
    }

    private static func color(for severity: ResourceSeverity) -> NSColor {
        switch severity {
        case .normal: return .labelColor
        case .warning: return .systemOrange
        case .critical: return .systemRed
        }
    }
}

/// Lettura dei soli contatori di DiscoBar. Non usa API dischi o rete.
private enum ResourceProcessProbe {
    static func read() -> ProcessResourceSample? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/ps")
        p.arguments = [
            "-p", String(ProcessInfo.processInfo.processIdentifier),
            "-o", "%cpu=", "-o", "rss=", "-o", "etime="
        ]
        p.environment = ["LC_ALL": "C", "LANG": "C"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        let finished = DispatchSemaphore(value: 0)
        p.terminationHandler = { _ in finished.signal() }
        do { try p.run() } catch { return nil }
        guard finished.wait(timeout: .now() + 2) == .success else {
            if p.isRunning { p.terminate() }
            return nil
        }
        guard p.terminationStatus == 0 else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard let report = String(data: data, encoding: .utf8) else { return nil }
        return ProcessResourceSample.parse(report)
    }
}

/// Il campionamento parte SOLO durante il tracciamento del menu e si ferma
/// immediatamente alla chiusura. Nessun timer in background a menu chiuso.
final class ResourceFooterMonitor {
    private let sampleQueue = DispatchQueue(label: "discobar.resource.footer", qos: .utility)
    private weak var view: ResourceFooterView?
    private var timer: Timer?
    private var inFlight = false
    private var generation = 0
    private var health = ResourceHealthPolicy()

    func start(view: ResourceFooterView) {
        stop()
        self.view = view
        health.reset()
        let t = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
            self?.requestSample()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        requestSample()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        generation += 1
        inFlight = false
        view = nil
        health.reset()
    }

    private func requestSample() {
        guard timer != nil, view != nil, !inFlight else { return }
        inFlight = true
        let token = generation
        sampleQueue.async { [weak self] in
            let reading = ResourceProcessProbe.read()
            DispatchQueue.main.async { [weak self] in
                guard let self, self.generation == token,
                      self.timer != nil, let view = self.view else { return }
                self.inFlight = false
                guard let reading else {
                    self.health.reset()
                    view.showUnavailable()
                    return
                }
                let level = self.health.evaluate(reading)
                view.update(sample: reading, health: level)
            }
        }
    }
}
