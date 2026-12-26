import Foundation

enum EjectionOutcome {
    case done(EjectionPlan)
    case refused(EjectionRefusal)
    /// Errore di macOS, per esempio "disco in uso". Non si ritenta e non si forza mai.
    case failed(Error)
    /// macOS non ha segnalato errori, ma questi volumi sono ancora montati.
    case incomplete([String])
}

/// Esegue le espulsioni, una alla volta. Le letture e l'operazione vera sono fornite da fuori:
/// i test usano dischi inventati e non possono toccare quelli reali.
final class Ejector {
    typealias Unmount = (_ url: URL, _ options: FileManager.UnmountOptions,
                         _ completion: @escaping (Error?) -> Void) -> Void

    private let probe: DiskProbe
    private let unmount: Unmount
    private let callbackQueue: DispatchQueue
    private let queue = DispatchQueue(label: "discobar.eject", qos: .userInitiated)

    init(probe: DiskProbe, callbackQueue: DispatchQueue = .main, unmount: @escaping Unmount) {
        self.probe = probe
        self.callbackQueue = callbackQueue
        self.unmount = unmount
    }

    /// Verifica soltanto: non tocca il disco.
    func plan(_ chosen: VolumeIdentity?, onlyThisVolume: Bool,
              completion: @escaping (Result<EjectionPlan, EjectionRefusal>) -> Void) {
        queue.async { [self] in
            let result = EjectionPolicy.plan(chosen, onlyThisVolume: onlyThisVolume, in: DiskSnapshot(probe))
            callbackQueue.async { completion(result) }
        }
    }

    /// Verifica soltanto, per "Espelli tutti": un piano per ogni disco fisico e il motivo di ogni esclusione.
    func plans(_ chosen: [(name: String, identity: VolumeIdentity?)],
               completion: @escaping ([EjectionPlan], [(name: String, refusal: EjectionRefusal)]) -> Void) {
        queue.async { [self] in
            let snapshot = DiskSnapshot(probe)
            var plans: [EjectionPlan] = [], skipped: [(name: String, refusal: EjectionRefusal)] = []
            for (name, identity) in chosen {
                switch EjectionPolicy.plan(identity, onlyThisVolume: false, in: snapshot) {
                case .success(let plan):
                    // Più volumi dello stesso disco: una sola espulsione.
                    if !plans.contains(where: { $0.diskID == plan.diskID }) { plans.append(plan) }
                case .failure(let refusal): skipped.append((name, refusal))
                }
            }
            callbackQueue.async { completion(plans, skipped) }
        }
    }

    /// Rilegge tutto da capo e procede solo se il disco è identico a quello del piano confermato.
    func perform(_ plan: EjectionPlan, completion: @escaping (EjectionOutcome) -> Void) {
        queue.async { [self] in
            func finish(_ outcome: EjectionOutcome) { callbackQueue.async { completion(outcome) } }

            switch EjectionPolicy.plan(plan.target, onlyThisVolume: !plan.wholeDisk, in: DiskSnapshot(probe)) {
            case .failure(let refusal): return finish(.refused(refusal))
            case .success(let fresh):
                guard fresh == plan, EjectionPolicy.isCurrent(plan, probe: probe) else { return finish(.refused(.changed)) }
            }
            // withoutUI: niente finestre di sistema, che potrebbero proporre l'espulsione forzata.
            var options: FileManager.UnmountOptions = [.withoutUI]
            if plan.wholeDisk { options.insert(.allPartitionsAndEjectDisk) }
            unmount(URL(fileURLWithPath: plan.target.mount.path, isDirectory: true), options) { [self] error in
                queue.async { [self] in
                    if let error { return finish(.failed(error)) }
                    let remaining = EjectionPolicy.stillMounted(plan, probe: probe)
                    finish(remaining.isEmpty ? .done(plan) : .incomplete(remaining))
                }
            }
        }
    }
}
