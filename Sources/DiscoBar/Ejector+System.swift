import Foundation

extension Ejector {
    /// L'unico punto dell'app che smonta o espelle. Non esiste un'opzione per forzare:
    /// se il disco è in uso, macOS rifiuta e DiscoBar mostra l'errore.
    static func system() -> Ejector {
        Ejector(probe: .system) { url, options, completion in
            FileManager.default.unmountVolume(at: url, options: options, completionHandler: completion)
        }
    }
}
