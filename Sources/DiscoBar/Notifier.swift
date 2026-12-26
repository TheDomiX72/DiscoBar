import AppKit
import UserNotifications

/// Notifiche di macOS e relativo permesso. Tutto lo stato si legge e si cambia sul main thread.
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    // Fuori da un bundle .app (es. `swift run`) UNUserNotificationCenter non è utilizzabile.
    private let isApp = Bundle.main.bundleURL.pathExtension == "app"
    private var authorization: UNAuthorizationStatus?
    /// Il permesso può cambiare in Impostazioni di Sistema mentre l'app è aperta.
    var onChange: (() -> Void)?

    var state: NotificationState {
        NotificationState(isApp: isApp, authorization: authorization, isWanted: Settings.notificationsEnabled)
    }

    override init() {
        super.init()
        if isApp { UNUserNotificationCenter.current().delegate = self }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    func refresh(then next: @escaping () -> Void = {}) {
        guard isApp else { return }
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            DispatchQueue.main.async {
                self?.authorization = settings.authorizationStatus
                self?.onChange?()
                next()
            }
        }
    }

    /// Non chiede mai il permesso per chi non ha attivato le notifiche. Se macOS lo ha dimenticato,
    /// per esempio dopo un aggiornamento dell'app, lo chiede di nuovo.
    func notify(title: String, body: String) {
        guard isApp, Settings.notificationsEnabled else { return }
        refresh { [weak self] in
            guard let self else { return }
            switch self.state {
            case .on: self.deliver(title: title, body: body)
            case .notAsked: self.ask { _ in if self.state == .on { self.deliver(title: title, body: body) } }
            default: break
            }
        }
    }

    /// Clic sulla voce del menu. `failure` riceve l'errore di macOS se il permesso non si può nemmeno chiedere.
    func click(failure: @escaping (Error) -> Void) {
        refresh { [weak self] in
            guard let self else { return }
            switch self.state.click {
            case .nothing: return
            case .turnOn: Settings.notificationsEnabled = true
            case .turnOff: Settings.notificationsEnabled = false
            case .openSettings:
                Settings.notificationsEnabled = true    // così basta il permesso di macOS
                self.openSettings()
            case .ask:
                Settings.notificationsEnabled = true
                self.ask { error in
                    // Se l'utente rifiuta, lo dice già la voce del menu.
                    if let error, self.state == .notAsked { failure(error) }
                }
            }
            self.onChange?()
        }
    }

    private func ask(then next: @escaping (Error?) -> Void) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { [weak self] _, error in
            self?.refresh { next(error) }
        }
    }

    private func deliver(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    private func openSettings() {
        let pane = "x-apple.systempreferences:com.apple.Notifications-Settings.extension"
        if let url = URL(string: pane + "?id=" + (Bundle.main.bundleIdentifier ?? "")) { NSWorkspace.shared.open(url) }
    }
}
