import CoreServices
import Foundation
import ServiceManagement

/// Lettura e modifica vere di "Apri al login". `register` parte soltanto da un clic dell'utente.
enum LoginItem {
    static var state: LoginItemState {
        let path = Bundle.main.bundleURL.resolvingSymlinksInPath().path
        return LoginItemState(bundlePath: path, status: SMAppService.mainApp.status,
                              isListed: (ObsoleteLoginItemList.self as LoginItemList.Type).paths().contains(path))
    }

    static func register() throws { try SMAppService.mainApp.register() }
    static func unregister() throws { try SMAppService.mainApp.unregister() }
    static func openSettings() { SMAppService.openSystemSettingsLoginItems() }
}

/// Percorsi delle app nell'elenco "Apri al login", comprese quelle aggiunte a mano. Sola lettura.
private protocol LoginItemList { static func paths() -> [String] }

/// L'API è dichiarata obsoleta, ma è la sola che legge quell'elenco senza privilegi. Se un giorno non
/// risponde più, l'elenco è vuoto e resta lo stato di SMAppService. Passare dal protocollo evita l'avviso.
private enum ObsoleteLoginItemList: LoginItemList {
    @available(macOS, deprecated: 10.11)
    static func paths() -> [String] {
        guard let list = LSSharedFileListCreate(nil, kLSSharedFileListSessionLoginItems.takeUnretainedValue(), nil)?.takeRetainedValue(),
              let items = LSSharedFileListCopySnapshot(list, nil)?.takeRetainedValue() as? [LSSharedFileListItem] else { return [] }
        // Mai finestre di sistema, mai dischi montati per risolvere un percorso.
        let flags = UInt32(kLSSharedFileListNoUserInteraction | kLSSharedFileListDoNotMountVolumes)
        return items.compactMap {
            (LSSharedFileListItemCopyResolvedURL($0, flags, nil)?.takeRetainedValue() as URL?)?.resolvingSymlinksInPath().path
        }
    }
}
