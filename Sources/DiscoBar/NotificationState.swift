import Foundation
import UserNotifications

/// "Notifiche": che cosa mostrare e che cosa fa il clic. La spunta c'è solo se una notifica arriverebbe davvero:
/// l'utente le vuole e macOS le permette. Funzione pura: i test non chiedono alcun permesso.
enum NotificationState: Equatable {
    enum Click: Equatable { case nothing, ask, turnOn, turnOff, openSettings }

    case unavailable            // non è un'app, per esempio con `swift run`
    case unknown                // permesso non ancora letto
    case notAsked
    case denied
    case off
    case on

    init(isApp: Bool, authorization: UNAuthorizationStatus?, isWanted: Bool) {
        guard isApp else { self = .unavailable; return }
        guard let authorization else { self = .unknown; return }
        switch authorization {
        case .notDetermined: self = .notAsked
        case .authorized, .provisional: self = isWanted ? .on : .off
        default: self = .denied
        }
    }

    var isEnabled: Bool { click != .nothing }
    var isChecked: Bool { self == .on }

    var click: Click {
        switch self {
        case .unavailable, .unknown: return .nothing
        case .notAsked: return .ask
        case .denied: return .openSettings
        case .off: return .turnOn
        case .on: return .turnOff
        }
    }

    var title: String {
        tr("Notifiche", "Notifications") + (self == .denied ? tr(" · bloccate da macOS", " · blocked by macOS") : "")
    }

    var toolTip: String? {
        switch self {
        case .unavailable: return tr("Disponibili solo aprendo DiscoBar come app", "Available only when DiscoBar is opened as an app")
        case .notAsked: return tr("Al clic macOS chiede il permesso", "macOS asks for permission when you click")
        case .denied: return tr("Per permetterle: Impostazioni di Sistema > Notifiche > DiscoBar", "To allow them: System Settings > Notifications > DiscoBar")
        case .off, .on: return tr("Spazio in esaurimento ed espulsioni riuscite", "Low disk space and completed ejections")
        case .unknown: return nil
        }
    }
}
