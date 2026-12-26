/// Dischi di backup Time Machine esclusi dalle operazioni di espulsione multipla.
/// La policy è pura e testabile senza AppKit o dischi reali.
/// Sceglie solo i candidati: le altre partizioni dello stesso disco le controlla EjectionPolicy.
enum EjectionSafetyPolicy {
    static func eligibleForBulkEject(isEjectable: Bool,
                                     isTimeMachine: Bool,
                                     isSupportedKind: Bool) -> Bool {
        isEjectable && isSupportedKind && !isTimeMachine
    }

    /// Identificativi delle righe del menu. Due dischi clonati hanno lo stesso UUID: senza il percorso
    /// un clic sulla riga di uno agirebbe sull'altro.
    static func rowIDs(_ volumes: [(uuid: String?, path: String)]) -> [String] {
        let counts = Dictionary(volumes.compactMap(\.uuid).map { ($0, 1) }, uniquingKeysWith: +)
        return volumes.map { volume in
            guard let uuid = volume.uuid else { return volume.path }
            return counts[uuid] == 1 ? uuid : uuid + "|" + volume.path
        }
    }
}
