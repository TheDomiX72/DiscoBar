import Foundation

/// Interpreta il campo "Part of Whole" di diskutil info, esclusivamente
/// per una partizione APFS gia identificata come Physical Store.
/// Un contenitore APFS synthesized NON e il disco hardware.
enum PhysicalStoreParentPolicy {
    static func wholeDisk(forStore expectedStore: String, diskutilInfo text: String) -> String? {
        guard APFSPhysicalStorePolicy.isValidBSDIdentifier(expectedStore),
              expectedStore.range(of: #"^disk[0-9]+s[0-9]+$"#, options: .regularExpression) != nil
        else { return nil }

        var observedStore: String?
        var observedWhole: String?
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let pieces = rawLine.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            guard pieces.count == 2 else { continue }
            let key = pieces[0].trimmingCharacters(in: .whitespaces)
            let value = pieces[1].trimmingCharacters(in: .whitespaces)
            switch key {
            case "Device Identifier":
                guard observedStore == nil else { return nil }
                observedStore = value
            case "Part of Whole":
                guard observedWhole == nil else { return nil }
                observedWhole = value
            default:
                break
            }
        }
        guard observedStore == expectedStore,
              let whole = observedWhole,
              whole.range(of: #"^disk[0-9]+$"#, options: .regularExpression) != nil,
              expectedStore.hasPrefix(whole + "s")
        else { return nil }
        return whole
    }

    /// Serve evidenza per tutti gli store APFS passati alla funzione.
    /// NON prova che le partizioni non montate siano tutte censite.
    static func wholeDisks(forStores stores: Set<String>, infoByStore: [String: String]) -> Set<String>? {
        guard !stores.isEmpty else { return nil }
        var wholeDisks = Set<String>()
        for store in stores {
            guard let text = infoByStore[store],
                  let physicalDisk = wholeDisk(forStore: store, diskutilInfo: text)
            else { return nil }
            wholeDisks.insert(physicalDisk)
        }
        return wholeDisks
    }
}
