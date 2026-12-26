/// Dischi di backup Time Machine esclusi dalle operazioni di espulsione multipla.
/// La policy è pura e testabile senza AppKit o dischi reali.
/// Nota: resta da proteggere anche eventuali altre partizioni dello stesso disco fisico.
enum EjectionSafetyPolicy {
    static func eligibleForBulkEject(isEjectable: Bool,
                                     isTimeMachine: Bool,
                                     isSupportedKind: Bool) -> Bool {
        isEjectable && isSupportedKind && !isTimeMachine
    }
}
