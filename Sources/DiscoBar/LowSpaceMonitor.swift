import Foundation
import UserNotifications

/// Avvisi di spazio basso: una notifica per attraversamento della soglia, con isteresi di 2 punti %.
final class LowSpaceMonitor: NSObject, UNUserNotificationCenterDelegate {
    private var alerted = Set<String>()
    // Fuori da un bundle .app (es. `swift run`) UNUserNotificationCenter non è utilizzabile.
    private let canNotify = Bundle.main.bundleURL.pathExtension == "app" && !AppMode.isLab

    override init() {
        super.init()
        if canNotify { UNUserNotificationCenter.current().delegate = self }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    func evaluate(_ volumes: [VolumeInfo]) {
        let threshold = Settings.lowSpacePercent
        guard threshold > 0 else { alerted.removeAll(); return }

        var next = Set<String>()
        for v in volumes {
            let low = v.isLow
            if low && !alerted.contains(v.id) {
                let pct = Int(v.freeFraction * 100)
                notify(title: tr("Spazio su disco in esaurimento", "Low disk space"),
                       body: "\(v.name): \(Fmt.bytes(v.free)) " + tr("liberi", "free") + " (\(pct)%)")
            }
            if DiskSpacePolicy.keepAlert(previouslyAlerted: alerted.contains(v.id), low: low,
                                        freeFraction: v.freeFraction, threshold: threshold) {
                next.insert(v.id)
            }
        }
        alerted = next
    }

    func notify(title: String, body: String) {
        guard canNotify, Settings.notificationsEnabled else { return }
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            let deliver = {
                let c = UNMutableNotificationContent()
                c.title = title
                c.body = body
                center.add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil))
            }
            switch settings.authorizationStatus {
            case .authorized, .provisional: deliver()
            case .notDetermined:
                center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
                    if granted { deliver() }
                }
            default: break
            }
        }
    }
}
