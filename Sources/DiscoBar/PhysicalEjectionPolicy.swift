/// Criterio conservativo per distinguere l'espulsione di un singolo volume
/// dallo smontaggio dell'intero dispositivo fisico.
/// 
/// In una release futura, i physicalDiskIDs dovranno provenire da una mappatura
/// macOS verificata (APFS physical stores / Disk Arbitration), NON dedotti
/// da un nome di volume o dal numero di un container sintetizzato.
struct PhysicalEjectionVolume: Equatable {
    let id: String
    let physicalDiskIDs: Set<String>?
    let isLocal: Bool
    let isEjectable: Bool
    let isProtected: Bool
}

enum PhysicalEjectionPolicy {
    /// Fail closed: se un'identita fisica locale e sconosciuta, nessuna
    /// espulsione whole-disk puo essere approvata con questo inventario.
    /// isProtected deve essere true per Time Machine, startup e dischi interni.
    static func permitsWholeDiskEject(
        targetID: String,
        inventory: [PhysicalEjectionVolume],
        inventoryIsComplete: Bool = false
    ) -> Bool {
        // I mountedVolumeURLs non includono i volumi APFS non montati o nascosti:
        // un inventario parziale NON puo autorizzare espulsioni whole-disk.
        guard inventoryIsComplete else { return false }
        let matches = inventory.filter { $0.id == targetID }
        guard matches.count == 1 else { return false }
        let target = matches[0]
        guard target.isLocal, target.isEjectable, !target.isProtected,
              let targetDisks = target.physicalDiskIDs, targetDisks.count == 1,
              !targetDisks.contains("") else { return false }

        for volume in inventory where volume.isLocal {
            guard let disks = volume.physicalDiskIDs,
                  !disks.isEmpty, !disks.contains("") else { return false }
            if !targetDisks.isDisjoint(with: disks) && volume.isProtected {
                return false
            }
        }
        return true
    }
}
