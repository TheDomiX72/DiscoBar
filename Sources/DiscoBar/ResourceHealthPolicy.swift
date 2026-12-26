import Foundation

/// Soglie INDICATIVE per il processo DiscoBar, non condizioni critiche di macOS.
/// CPU: serve persistenza di 3 campioni (5 secondi tra campioni).
/// RSS: soglie assolute di diagnostica dell'app, non pressione memoria del sistema.
enum ResourceSeverity: Int, Equatable {
    case normal
    case warning
    case critical

    var symbol: String {
        switch self {
        case .normal: return ""
        case .warning: return "!"
        case .critical: return "!!"
        }
    }
}

struct ResourceHealth: Equatable {
    let cpu: ResourceSeverity
    let memory: ResourceSeverity
}

/// Un monitor appena aperto parte senza diagnosi storiche; evita falsi allarmi
/// quando il processo esegue una brevissima operazione di aggiornamento.
struct ResourceHealthPolicy {
    private(set) var cpuWarningSamples = 0
    private(set) var cpuCriticalSamples = 0

    mutating func reset() {
        cpuWarningSamples = 0
        cpuCriticalSamples = 0
    }

    mutating func evaluate(_ sample: ProcessResourceSample) -> ResourceHealth {
        cpuWarningSamples = sample.cpuPercent >= 60 ? min(3, cpuWarningSamples + 1) : 0
        cpuCriticalSamples = sample.cpuPercent >= 100 ? min(3, cpuCriticalSamples + 1) : 0
        let cpu: ResourceSeverity
        if cpuCriticalSamples >= 3 { cpu = .critical }
        else if cpuWarningSamples >= 3 { cpu = .warning }
        else { cpu = .normal }

        let memory: ResourceSeverity
        if sample.rssMiB >= 512 { memory = .critical }
        else if sample.rssMiB >= 256 { memory = .warning }
        else { memory = .normal }
        return ResourceHealth(cpu: cpu, memory: memory)
    }
}
