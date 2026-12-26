/// Ultima barriera prima di creare un permesso di espulsione.
/// Ogni valore arriva da una lettura appena fatta (EjectionPolicy): qui nessun valore è fisso.
enum UnmountAuthorizationPolicy {
    static func permitsUnmount(
        isEjectable: Bool,
        isProtected: Bool,
        wholeDisk: Bool,
        identityVerified: Bool,
        fullPhysicalInventoryVerified: Bool
    ) -> Bool {
        guard isEjectable, !isProtected, identityVerified else { return false }
        return !wholeDisk || fullPhysicalInventoryVerified
    }
}
