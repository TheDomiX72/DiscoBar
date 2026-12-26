import Foundation

/// Decodifica conservativa delle identità APFS restituite da
/// /usr/sbin/diskutil info -plist <volume>.
/// I valori sono *physical store* (es. disk5s2), non il disco hardware (disk5).
/// Il mapping verso il device fisico richiede ancora la verifica del parent
/// e l'inventario di tutte le partizioni, anche quelle non montate.
enum APFSPhysicalStorePolicy {
    static func storeIDs(from plist: [String: Any]) -> Set<String>? {
        guard let stores = plist["APFSPhysicalStores"] as? [[String: Any]],
              !stores.isEmpty else { return nil }
        var ids = Set<String>()
        for entry in stores {
            guard let id = entry["APFSPhysicalStore"] as? String,
                  isValidBSDIdentifier(id),
                  ids.insert(id).inserted else { return nil }
        }
        return ids
    }

    /// Non trasformare mai disk6 (container sintetizzato) in disk5 per
    /// convenzione numerica: il disco hardware va risolto con API macOS.
    static func isValidBSDIdentifier(_ id: String) -> Bool {
        id.range(of: #"^disk[0-9]+(s[0-9]+)*$"#, options: .regularExpression) != nil
    }
}
