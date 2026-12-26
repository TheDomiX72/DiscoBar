import Foundation

// MARK: - Localizzazione minimale (IT / EN) senza bundle di risorse
func tr(_ it: String, _ en: String) -> String { AppLanguage.isItalian ? it : en }

enum AppLanguage {
    /// Italiano solo se è la prima lingua del Mac, o quella scelta per l'app; altrimenti inglese.
    static let isItalian = (Locale.preferredLanguages.first ?? "en").hasPrefix("it")

    /// Applica la stessa scelta ai messaggi di macOS, che altrimenti userebbe l'italiano anche come seconda
    /// lingua di un Mac in francese. Va chiamata prima di AppKit. Vale solo in memoria: non salva nulla.
    static func applyToSystemMessages() {
        var arguments = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        arguments["AppleLanguages"] = [isItalian ? "it" : "en"]
        UserDefaults.standard.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
    }
}

// MARK: - Build predefinita / release
// `isLab` è vero nella build predefinita, che non ha una firma Developer ID: notifiche e
// apertura al login non sono disponibili. È deciso in compilazione, non da Info.plist.
// L'espulsione non dipende dalla build: la decide EjectionPolicy.
enum AppMode {
    static let isLab: Bool = {
        #if DISCOBAR_PRODUCTION
        return false
        #else
        return true
        #endif
    }()
}

// MARK: - Impostazioni
enum ByteUnit: Int { case decimal = 0, binary = 1 }

enum Settings {
    private static let d = UserDefaults.standard

    static var unit: ByteUnit {
        get { ByteUnit(rawValue: d.integer(forKey: "unit")) ?? .decimal }
        set { d.set(newValue.rawValue, forKey: "unit") }
    }
    /// Soglia di avviso in % di spazio libero. 0 = disattivato.
    static var lowSpacePercent: Int {
        get { max(0, min(100, d.object(forKey: "lowSpacePercent") as? Int ?? 10)) }
        set { d.set(max(0, min(100, newValue)), forKey: "lowSpacePercent") }
    }
    static var notificationsEnabled: Bool {
        get { d.object(forKey: "notifications") as? Bool ?? true }
        set { d.set(newValue, forKey: "notifications") }
    }
    /// Volume mostrato nella barra dei menu (nil = disco di avvio).
    static var titleVolumeID: String? {
        get { d.string(forKey: "titleVolumeID") }
        set { d.set(newValue, forKey: "titleVolumeID") }
    }
}

// MARK: - Formattazione (solo main thread)
enum Fmt {
    private static let formatter: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.allowedUnits = [.useMB, .useGB, .useTB]
        f.includesUnit = true
        return f
    }()

    static func bytes(_ n: Int64) -> String {
        formatter.countStyle = Settings.unit == .binary ? .binary : .file
        return formatter.string(fromByteCount: n)
    }
}
