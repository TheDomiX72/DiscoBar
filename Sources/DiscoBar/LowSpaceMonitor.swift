import Foundation

/// Avvisi di spazio basso: una notifica per attraversamento della soglia, con isteresi di 2 punti %.
final class LowSpaceMonitor {
    private var alerted = Set<String>()
    private let notifier: Notifier

    init(notifier: Notifier) { self.notifier = notifier }

    func evaluate(_ volumes: [VolumeInfo]) {
        let threshold = Settings.lowSpacePercent
        // Con le notifiche spente non si annota nulla: chi le attiva è avvisato anche dei dischi già pieni.
        guard threshold > 0, Settings.notificationsEnabled else { alerted.removeAll(); return }

        var next = Set<String>()
        for v in volumes {
            let low = v.isLow
            if low && !alerted.contains(v.id) {
                let pct = Int(v.freeFraction * 100)
                notifier.notify(title: tr("Spazio su disco in esaurimento", "Low disk space"),
                                body: "\(v.name): \(Fmt.bytes(v.free)) " + tr("liberi", "free") + " (\(pct)%)")
            }
            if DiskSpacePolicy.keepAlert(previouslyAlerted: alerted.contains(v.id), low: low,
                                        freeFraction: v.freeFraction, threshold: threshold) {
                next.insert(v.id)
            }
        }
        alerted = next
    }
}
