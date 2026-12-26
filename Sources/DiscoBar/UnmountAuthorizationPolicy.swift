/// Ultima barriera prima di qualunque smontaggio nel codice LAB.
/// La certificazione runtime è volutamente false finché l'inventario fisico,
/// compresi i volumi non montati, non sarà verificato.
enum UnmountAuthorizationPolicy {
    static let runtimeCertified = false

    static func permitsUnmount(
        isLab: Bool,
        isEjectable: Bool,
        isProtected: Bool,
        wholeDisk: Bool,
        identityVerified: Bool,
        fullPhysicalInventoryVerified: Bool,
        certified: Bool = runtimeCertified
    ) -> Bool {
        guard certified, !isLab, isEjectable, !isProtected, identityVerified else { return false }
        return !wholeDisk || fullPhysicalInventoryVerified
    }
}
