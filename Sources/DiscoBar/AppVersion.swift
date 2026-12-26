import Foundation

/// Data di rilascio: "2026-12-26", oppure "2026-11" se il giorno non è documentato.
struct ReleaseDate: Equatable {
    let iso: String
    let year: Int, month: Int
    let day: Int?

    init?(_ iso: String) {
        let parts = iso.split(separator: "-", omittingEmptySubsequences: false)
        let numbers = parts.compactMap { Int($0) }
        guard iso.range(of: #"^[0-9]{4}-[0-9]{2}(-[0-9]{2})?$"#, options: .regularExpression) != nil,
              numbers.count == parts.count, (1...12).contains(numbers[1]) else { return nil }
        self.iso = iso
        year = numbers[0]
        month = numbers[1]
        day = numbers.count == 3 ? numbers[2] : nil
        // Un giorno impossibile, come il 31 novembre, non viene accettato.
        if let day {
            let calendar = Calendar(identifier: .gregorian)
            guard DateComponents(calendar: calendar, year: year, month: month, day: day).isValidDate(in: calendar) else { return nil }
        }
    }

    /// "26/12/2026" e "26 Dec 2026"; senza giorno "novembre 2026" e "November 2026".
    func text(italian: Bool = AppLanguage.isItalian) -> String {
        let name = (italian ? Self.italianMonths : Self.englishMonths)[month - 1]
        guard let day else { return "\(name) \(year)" }
        return italian ? String(format: "%02d/%02d/%04d", day, month, year) : "\(day) \(name.prefix(3)) \(year)"
    }

    private static let italianMonths = ["gennaio", "febbraio", "marzo", "aprile", "maggio", "giugno", "luglio",
                                        "agosto", "settembre", "ottobre", "novembre", "dicembre"]
    private static let englishMonths = ["January", "February", "March", "April", "May", "June", "July",
                                        "August", "September", "October", "November", "December"]
}

/// Versione in uso. L'unica fonte è Info.plist: niente numeri scritti altrove nel codice.
struct AppVersion: Equatable {
    let number: String?         // nil fuori da un'app, per esempio con `swift run`
    let date: ReleaseDate?

    static let current = AppVersion(info: Bundle.main.infoDictionary)

    init(info: [String: Any]?) {
        number = info?["CFBundleShortVersionString"] as? String
        date = (info?["DiscoBarReleaseDate"] as? String).flatMap(ReleaseDate.init)
    }

    /// Per esempio v1.2.1
    var label: String { number.map { "v" + $0 } ?? "dev" }

    /// Per esempio v1.2.1 · 26/12/2026
    var labelWithDate: String { label + (date.map { " · " + $0.text() } ?? "") }
}
