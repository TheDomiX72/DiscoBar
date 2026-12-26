import Foundation

// Versioni, date e testi della Cronologia. test_static.sh confronta poi versioni e date con CHANGELOG e Info.plist.

private func numbers(_ version: String) -> [Int] { version.split(separator: ".", omittingEmptySubsequences: false).compactMap { Int($0) } }

/// La regola di CONTRIBUTING.md: sale di uno una sola cifra e quelle alla sua destra tornano a zero.
private func isNext(_ new: String, after old: String) -> Bool {
    let n = numbers(new), o = numbers(old)
    guard n.count == 3, o.count == 3 else { return false }
    return n == [o[0] + 1, 0, 0] || n == [o[0], o[1] + 1, 0] || n == [o[0], o[1], o[2] + 1]
}

private func testReleaseDates() {
    let day = ReleaseDate("2026-12-26"), month = ReleaseDate("2026-11")
    check(day?.text(italian: true) == "26/12/2026" && day?.text(italian: false) == "26 Dec 2026", "release day in both languages")
    check(month?.text(italian: true) == "novembre 2026" && month?.text(italian: false) == "November 2026", "undocumented day: only the month, never an invented day")
    check(ReleaseDate("2027-03-05")?.text(italian: true) == "05/03/2027" && ReleaseDate("2027-03-05")?.text(italian: false) == "5 Mar 2027", "single-digit day")
    check(["", "11.2026", "2026", "2026-13", "2026-00", "2026-11-31", "2026-1-1", "2026-12-26 ", "26/12/2026", "2026-12-"].allSatisfy { ReleaseDate($0) == nil },
          "impossible or old-format dates refused")
}

private func testAppVersion() {
    let current = AppVersion(info: ["CFBundleShortVersionString": "3.4.5", "DiscoBarReleaseDate": "2027-01-02"])
    check(current.label == "v3.4.5" && current.labelWithDate == "v3.4.5 · " + tr("02/01/2027", "2 Jan 2027"), "version and date come from Info.plist")
    check(AppVersion(info: nil).label == "dev" && AppVersion(info: ["CFBundleShortVersionString": "3.4.5", "DiscoBarReleaseDate": "11.2026"]).labelWithDate == "v3.4.5",
          "missing or unreadable values are left out, not invented")
    let count = Release.all.count
    check(Release.summary(of: current, italian: true) == "Versione attuale v3.4.5 · rilasciata il 02/01/2027 · \(count) versioni in totale", "history summary in Italian")
    check(Release.summary(of: current, italian: false) == "Current version v3.4.5 · released 2 Jan 2027 · \(count) versions in total", "history summary in English")
}

private func testHistory() {
    let all = Release.all
    check(Set(all.map(\.version)).count == all.count, "no two releases share a number")
    check(all.last?.version == "1.0.0" && zip(all, all.dropFirst()).allSatisfy { isNext($0.version, after: $1.version) }, "versions follow the numbering rule, newest first, none missing")
    check(["1.2.3", "2.0.0", "1.3.0"].allSatisfy { isNext($0, after: "1.2.2") } && ["1.2.2", "1.2.4", "1.3.1", "2.0.1", "2.1.0", "1.2", "1.1.9"].allSatisfy { !isNext($0, after: "1.2.2") },
          "numbering rule accepts only one step")
    // Con il solo mese si confrontano i mesi: "2026-10" e "2026-10-26" sono compatibili.
    check(zip(all, all.dropFirst()).allSatisfy { new, old in
        let length = min(new.date.iso.count, old.date.iso.count)
        return new.date.iso.prefix(length) >= old.date.iso.prefix(length)
    }, "release dates never go backwards")
    check(all.allSatisfy { !$0.changes.isEmpty }, "every release lists its changes")
    let texts = all.flatMap { [$0.title] + $0.changes }
    check(texts.allSatisfy { text in [text.it, text.en].allSatisfy { !$0.isEmpty && $0 == $0.trimmingCharacters(in: .whitespacesAndNewlines) } && text.it != text.en },
          "every history text exists in Italian and English")
    check(all.flatMap(\.changes).allSatisfy { $0.it.hasSuffix(".") && $0.en.hasSuffix(".") }, "every change is a complete sentence")
    // Una parola tipica dell'altra lingua segnala due testi scambiati.
    func words(_ text: String) -> Set<String> { Set(text.lowercased().components(separatedBy: CharacterSet.letters.inverted)) }
    check(texts.allSatisfy { words($0.it).isDisjoint(with: ["the", "you", "and", "with", "disks"]) && words($0.en).isDisjoint(with: ["il", "di", "che", "con", "dischi", "una"]) },
          "Italian and English texts are not swapped")
}

func runVersionTests() {
    testReleaseDates()
    testAppVersion()
    testHistory()
}
