import Foundation
import ServiceManagement

/// "Apri al login": che cosa mostrare e che cosa fa il clic, secondo lo stato riferito da macOS.
/// Funzione pura: i test non registrano nulla.
enum LoginItemState: Equatable {
    enum Click: Equatable { case nothing, register, unregister, openSettings }

    /// Fuori da /Applications: macOS avvierebbe una copia che può essere spostata o ricompilata.
    case wrongFolder(isOn: Bool)
    case off
    case on
    case needsApproval
    /// È già tra gli elementi login, ma non ce l'ha messa questa voce: aggiunta a mano o da una versione precedente.
    case alreadyListed

    init(bundlePath: String, status: SMAppService.Status, isListed: Bool) {
        guard bundlePath.hasPrefix("/Applications/"), bundlePath.hasSuffix(".app") else {
            self = .wrongFolder(isOn: status == .enabled)
            return
        }
        switch status {
        case .enabled: self = .on
        case .requiresApproval: self = .needsApproval
        // .notFound non è un errore: macOS non ha mai visto questa app tra gli elementi login.
        default: self = isListed ? .alreadyListed : .off
        }
    }

    var isEnabled: Bool { click != .nothing }

    var isChecked: Bool {
        switch self {
        case .on, .alreadyListed: return true
        case .wrongFolder(let isOn): return isOn
        case .off, .needsApproval: return false
        }
    }

    var click: Click {
        switch self {
        case .wrongFolder: return .nothing
        case .off: return .register
        case .on: return .unregister
        case .needsApproval, .alreadyListed: return .openSettings
        }
    }

    var title: String {
        let name = tr("Apri al login", "Launch at Login")
        switch self {
        case .needsApproval: return name + tr(" · approvazione richiesta", " · approval required")
        case .alreadyListed: return name + tr(" · già negli elementi login", " · already in Login Items")
        default: return name
        }
    }

    var toolTip: String? {
        let place = tr("Impostazioni di Sistema > Generali > Elementi login", "System Settings > General > Login Items")
        switch self {
        case .wrongFolder:
            return tr("Disponibile solo se DiscoBar è nella cartella Applicazioni", "Available only when DiscoBar is in the Applications folder")
        case .needsApproval:
            return tr("In attesa della tua approvazione in ", "Waiting for your approval in ") + place
        case .alreadyListed:
            return tr("Aggiunta a mano o da una versione precedente: DiscoBar non la aggiunge di nuovo. Per toglierla: ",
                      "Added by hand or by an earlier version: DiscoBar does not add it again. To remove it: ") + place
        case .off, .on: return nil
        }
    }
}
