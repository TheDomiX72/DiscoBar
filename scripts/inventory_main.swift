import Foundation

let inputPath = CommandLine.arguments.dropFirst().first ?? ""
guard !inputPath.isEmpty,
      let data = try? Data(contentsOf: URL(fileURLWithPath: inputPath)),
      let parsed = try? PropertyListSerialization.propertyList(from: data, format: nil),
      let root = parsed as? [String: Any],
      let inventory = DiskPartitionInventoryPolicy.parse(root) else {
    fputs("Inventario non valido o non supportato: nessuna certificazione di sicurezza.\n", stderr)
    exit(2)
}

print("=== INVENTARIO DISKUTIL (CANDIDATO, SOLA LETTURA) ===")
for id in inventory.wholeDisks {
    let entries = inventory.entries.filter { $0.containerID == id }
    print("\n\(id) — \(entries.count) elementi riportati")
    if entries.isEmpty { print("  Nessuna partizione nella struttura riportata (verificare il tipo di disco)") }
    for entry in entries {
        let kind = entry.kind == .partition ? "partizione" : "volume APFS"
        let mount = entry.mountPoint == nil ? "mount non riportato" : "mount riportato"
        print("  \(entry.id) — \(kind) — \(mount)")
    }
}
print("\nATTENZIONE: elenco non certificato come completo per l'espulsione.")
print("Non sono stati interrogati i contenuti dei volumi né eseguite modifiche.")
