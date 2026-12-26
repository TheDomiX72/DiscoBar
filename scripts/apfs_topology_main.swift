import Foundation

// Diagnostica ad hoc per il Mac: NON appartiene al runtime dell'app e non
// abilita nessuna espulsione. Mostra solo disk IDs, physical store e ruoli.
guard CommandLine.arguments.count == 3 else {
    fputs("Uso: report <diskutil-list.plist> <diskutil-apfs-list.txt>\n", stderr)
    exit(2)
}

func loadInventory(_ path: String) -> DiskPartitionInventory? {
    guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
          let plist = try? PropertyListSerialization.propertyList(from: data, format: nil),
          let dictionary = plist as? [String: Any] else { return nil }
    return DiskPartitionInventoryPolicy.parse(dictionary)
}

guard let inventory = loadInventory(CommandLine.arguments[1]),
      let report = try? String(contentsOfFile: CommandLine.arguments[2], encoding: .utf8),
      let groups = APFSContainerTopologyPolicy.parse(report) else {
    fputs("Topologia incompleta o output diskutil non supportato: nessuna autorizzazione.\n", stderr)
    exit(3)
}

func readStoreInfo(_ store: String) -> String? {
    guard store.range(of: #"^disk[0-9]+s[0-9]+$"#, options: .regularExpression) != nil else {
        return nil
    }
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/sbin/diskutil")
    p.arguments = ["info", store]  // solo lettura, nome di device validato
    let pipe = Pipe()
    p.standardOutput = pipe
    p.standardError = FileHandle.nullDevice
    let semaphore = DispatchSemaphore(value: 0)
    p.terminationHandler = { _ in semaphore.signal() }
    do { try p.run() } catch { return nil }
    guard semaphore.wait(timeout: .now() + 5) == .success else {
        if p.isRunning { p.terminate() }
        return nil
    }
    guard p.terminationStatus == 0 else { return nil }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    return String(data: data, encoding: .utf8)
}

var parents: [String: String] = [:]
for store in Set(groups.flatMap(\.physicalStoreIDs)).sorted() {
    guard let info = readStoreInfo(store) else {
        fputs("Physical Store \(store) non leggibile: topologia NON verificata.\n", stderr)
        exit(4)
    }
    parents[store] = info
}
guard let links = APFSContainerTopologyPolicy.resolve(groups, inventory: inventory,
                                                         diskutilInfoByStore: parents) else {
    fputs("Identità fisica/APFS non conciliabile: inventario NON verificato.\n", stderr)
    exit(5)
}

print("=== DISCOBAR LAB | CORRELAZIONE APFS | SOLA LETTURA ===")
for link in links {
    print("\n\(link.containerID) — physical store: \(link.physicalStoreIDs.sorted().joined(separator: ", "))")
    print("  Disco hardware verificato: \(link.wholeDiskIDs.sorted().joined(separator: ", "))")
    for id in link.volumeRoles.keys.sorted() {
        let role = String(describing: link.volumeRoles[id]!)
        print("  Volume \(id) — ruolo: \(role)")
    }
    print("  Ruoli sensibili nel container: \(link.hasProtectedRole ? "SI" : "nessuno segnalato")")
    let protectedHardware = APFSContainerTopologyPolicy.protectedWholeDiskIDs(in: links)
    let sharedProtection = !link.wholeDiskIDs.isDisjoint(with: protectedHardware)
    print("  Ruolo protetto su questo hardware (anche sibling): \(sharedProtection ? "SI" : "non rilevato nei container mappati")")
    // La mancanza di ruoli sensibili NON costituisce un'autorizzazione di eject.
}

let uncovered = APFSContainerTopologyPolicy.unresolvedRootIDs(inventory: inventory, links: links)
let unlinked = APFSContainerTopologyPolicy.unlinkedPartitionIDs(inventory: inventory, links: links)
print("\n=== COPERTURA DEL REPORT ATTUALE ===")
print("Container APFS collegati: \(links.count)")
if !APFSContainerTopologyPolicy.containsBackupRole(in: links) {
    print("ATTENZIONE: nessun ruolo APFS Backup/Sidecar riportato ADESSO.")
    print("Non implica che il precedente disco di backup sia guasto, cancellato o scollegato.")
}
if !uncovered.isEmpty {
    print("Root ID non correlati ai link APFS: \(uncovered.joined(separator: ", "))")
    print("Potrebbero essere device di servizio, container o hardware: classificazione NON disponibile.")
}
if !unlinked.isEmpty {
    print("Partizioni non dimostrate physical store APFS: \(unlinked.joined(separator: ", "))")
    print("Possono includere partizioni EFI o altri formati; nessuna ipotesi sul contenuto.")
}

print("\nATTENZIONE: anche un mapping riuscito NON certifica la completezza fisica.")
print("I dati riguardano solo container e store riportati. Nessuna espulsione autorizzata.")
print("Nessun nome volume, UUID o percorso personale è stato stampato.")
