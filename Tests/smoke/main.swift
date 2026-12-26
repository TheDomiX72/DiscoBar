import Foundation

// Usato da test_static.sh dentro un'app finta con il vero Info.plist: in che lingua risponde macOS a un disco in uso?
if CommandLine.arguments.contains("--language") {
    AppLanguage.applyToSystemMessages()
    print(tr("it", "en"), NSError(domain: NSCocoaErrorDomain, code: NSFileManagerUnmountBusyError).localizedDescription, separator: ": ")
    exit(0)
}

// Usato da test_static.sh: "versione data" di ogni voce della Cronologia, dalla più recente.
if CommandLine.arguments.contains("--versions") {
    for release in Release.all { print(release.version, release.date.iso) }
    exit(0)
}

func check(_ ok: @autoclosure () -> Bool, _ name: String) {
    guard ok() else { fatalError("FAILED: \(name)") }
    print("PASS: \(name)")
}
check(DiskSpacePolicy.availableBytes(total: 100, reportedFree: -2) == 0, "negative capacity")
check(DiskSpacePolicy.availableBytes(total: 100, reportedFree: 120) == 100, "capacity > total")
check(DiskSpacePolicy.freeFraction(total: 0, free: 20) == 1, "zero total")
check(DiskSpacePolicy.isLow(total: 100, free: 9, threshold: 10, eligible: true), "low threshold")
check(!DiskSpacePolicy.isLow(total: 100, free: 10, threshold: 10, eligible: true), "threshold exact")
check(!DiskSpacePolicy.isLow(total: 100, free: 9, threshold: 10, eligible: false), "eligibility")
check(DiskSpacePolicy.keepAlert(previouslyAlerted: true, low: false, freeFraction: 0.11, threshold: 10), "hysteresis")
check(!DiskSpacePolicy.keepAlert(previouslyAlerted: true, low: false, freeFraction: 0.12, threshold: 10), "hysteresis reset")
check(!DiskSpacePolicy.keepAlert(previouslyAlerted: true, low: false, freeFraction: 0.09, threshold: 0), "disabled")

check(EjectionSafetyPolicy.eligibleForBulkEject(isEjectable: true, isTimeMachine: false, isSupportedKind: true), "bulk normal external")
check(!EjectionSafetyPolicy.eligibleForBulkEject(isEjectable: true, isTimeMachine: true, isSupportedKind: true), "bulk excludes Time Machine")
check(!EjectionSafetyPolicy.eligibleForBulkEject(isEjectable: false, isTimeMachine: false, isSupportedKind: true), "bulk excludes non ejectable")
check(!EjectionSafetyPolicy.eligibleForBulkEject(isEjectable: true, isTimeMachine: false, isSupportedKind: false), "bulk excludes unsupported kind")


let disk0System = PhysicalEjectionVolume(id: "System", physicalDiskIDs: ["disk0"], isLocal: true, isEjectable: false, isProtected: true)
let disk0Data = PhysicalEjectionVolume(id: "Internal", physicalDiskIDs: ["disk0"], isLocal: true, isEjectable: false, isProtected: true)
let disk5TM = PhysicalEjectionVolume(id: "Backup", physicalDiskIDs: ["disk5"], isLocal: true, isEjectable: true, isProtected: true)
let disk7Media = PhysicalEjectionVolume(id: "USB media", physicalDiskIDs: ["disk7"], isLocal: true, isEjectable: true, isProtected: false)
let sampleInventory = [disk0System, disk0Data, disk5TM, disk7Media]
check(PhysicalEjectionPolicy.permitsWholeDiskEject(targetID: "USB media", inventory: sampleInventory, inventoryIsComplete: true), "physical distinct external allowed")
check(!PhysicalEjectionPolicy.permitsWholeDiskEject(targetID: "Backup", inventory: sampleInventory, inventoryIsComplete: true), "physical Time Machine blocked")
check(!PhysicalEjectionPolicy.permitsWholeDiskEject(targetID: "Internal", inventory: sampleInventory, inventoryIsComplete: true), "physical internal data blocked")
check(!PhysicalEjectionPolicy.permitsWholeDiskEject(targetID: "System", inventory: sampleInventory, inventoryIsComplete: true), "physical system blocked")
check(!PhysicalEjectionPolicy.permitsWholeDiskEject(targetID: "missing", inventory: sampleInventory, inventoryIsComplete: true), "physical unknown target blocked")
check(!PhysicalEjectionPolicy.permitsWholeDiskEject(targetID: "USB media", inventory: sampleInventory + [PhysicalEjectionVolume(id: "TM sibling", physicalDiskIDs: ["disk7"], isLocal: true, isEjectable: true, isProtected: true)], inventoryIsComplete: true), "physical sibling backup blocked")
check(!PhysicalEjectionPolicy.permitsWholeDiskEject(targetID: "USB media", inventory: sampleInventory + [PhysicalEjectionVolume(id: "unresolved local", physicalDiskIDs: nil, isLocal: true, isEjectable: true, isProtected: false)], inventoryIsComplete: true), "physical unresolved local fails closed")
check(PhysicalEjectionPolicy.permitsWholeDiskEject(targetID: "USB media", inventory: sampleInventory + [PhysicalEjectionVolume(id: "SMB share", physicalDiskIDs: nil, isLocal: false, isEjectable: true, isProtected: false)], inventoryIsComplete: true), "physical network bypasses local topology")
check(!PhysicalEjectionPolicy.permitsWholeDiskEject(targetID: "USB media", inventory: sampleInventory + [disk7Media], inventoryIsComplete: true), "physical ambiguous duplicated ID blocked")
check(!PhysicalEjectionPolicy.permitsWholeDiskEject(targetID: "Fusion", inventory: sampleInventory + [PhysicalEjectionVolume(id: "Fusion", physicalDiskIDs: ["disk7", "disk8"], isLocal: true, isEjectable: true, isProtected: false)], inventoryIsComplete: true), "physical multi-store fails closed")
check(!PhysicalEjectionPolicy.permitsWholeDiskEject(targetID: "No physical ID", inventory: sampleInventory + [PhysicalEjectionVolume(id: "No physical ID", physicalDiskIDs: nil, isLocal: true, isEjectable: true, isProtected: false)], inventoryIsComplete: true), "physical unknown identity blocked")

check(!PhysicalEjectionPolicy.permitsWholeDiskEject(targetID: "USB media", inventory: sampleInventory), "physical incomplete inventory default denied")

let systemStore = ["APFSPhysicalStores": [["APFSPhysicalStore": "disk0s2"]]]
let dataStore = ["APFSPhysicalStores": [["APFSPhysicalStore": "disk0s3"]]]
let backupStore = ["APFSPhysicalStores": [["APFSPhysicalStore": "disk5s2"]]]
check(APFSPhysicalStorePolicy.storeIDs(from: systemStore) == Set(["disk0s2"]), "apfs system physical store")
check(APFSPhysicalStorePolicy.storeIDs(from: dataStore) == Set(["disk0s3"]), "apfs data physical store")
check(APFSPhysicalStorePolicy.storeIDs(from: backupStore) == Set(["disk5s2"]), "apfs backup physical store")
check(APFSPhysicalStorePolicy.storeIDs(from: ["APFSPhysicalStores": [["APFSPhysicalStore": "disk1s1"], ["APFSPhysicalStore": "disk2s1"]]]) == Set(["disk1s1", "disk2s1"]), "apfs fusion store set")
check(APFSPhysicalStorePolicy.storeIDs(from: [:]) == nil, "apfs missing stores denied")
check(APFSPhysicalStorePolicy.storeIDs(from: ["APFSPhysicalStores": [["APFSPhysicalStore": "disk5s2"], ["APFSPhysicalStore": "disk5s2"]]]) == nil, "apfs duplicate stores denied")
check(APFSPhysicalStorePolicy.storeIDs(from: ["APFSPhysicalStores": [["APFSPhysicalStore": "../disk0s2"]]]) == nil, "apfs malformed identifier denied")
check(APFSPhysicalStorePolicy.storeIDs(from: ["APFSPhysicalStores": [String]()]) == nil, "apfs empty stores denied")


let physicalSystem = """
  Device Identifier:         disk0s2
  Part of Whole:             disk0
  Protocol:                  Apple Fabric
"""
let physicalData = """
  Device Identifier:         disk0s3
  Part of Whole:             disk0
"""
let physicalBackup = """
  Device Identifier:         disk5s2
  Part of Whole:             disk5
  Protocol:                  USB
"""
check(PhysicalStoreParentPolicy.wholeDisk(forStore: "disk0s2", diskutilInfo: physicalSystem) == "disk0", "parent system store")
check(PhysicalStoreParentPolicy.wholeDisk(forStore: "disk0s3", diskutilInfo: physicalData) == "disk0", "parent Internal store")
check(PhysicalStoreParentPolicy.wholeDisk(forStore: "disk5s2", diskutilInfo: physicalBackup) == "disk5", "parent Time Machine store")
check(PhysicalStoreParentPolicy.wholeDisks(forStores: ["disk0s2", "disk0s3"], infoByStore: ["disk0s2": physicalSystem, "disk0s3": physicalData]) == Set(["disk0"]), "parent shared internal device")
check(PhysicalStoreParentPolicy.wholeDisks(forStores: ["disk0s2", "disk5s2"], infoByStore: ["disk0s2": physicalSystem, "disk5s2": physicalBackup]) == Set(["disk0", "disk5"]), "parent distinct physical devices")
check(PhysicalStoreParentPolicy.wholeDisks(forStores: ["disk0s2", "disk5s2"], infoByStore: ["disk0s2": physicalSystem]) == nil, "parent missing store evidence denied")
check(PhysicalStoreParentPolicy.wholeDisks(forStores: [], infoByStore: [:]) == nil, "parent empty store inventory denied")
check(PhysicalStoreParentPolicy.wholeDisk(forStore: "disk0s2", diskutilInfo: physicalBackup) == nil, "parent wrong device identifier denied")
check(PhysicalStoreParentPolicy.wholeDisk(forStore: "disk0s2", diskutilInfo: "Device Identifier: disk0s2\nPart of Whole: disk5") == nil, "parent unrelated hardware denied")
check(PhysicalStoreParentPolicy.wholeDisk(forStore: "disk0s2", diskutilInfo: "Device Identifier: disk0s2") == nil, "parent missing link denied")
check(PhysicalStoreParentPolicy.wholeDisk(forStore: "disk0s2", diskutilInfo: "Device Identifier: disk0s2\nPart of Whole: disk0\nPart of Whole: disk0") == nil, "parent duplicated link denied")
check(PhysicalStoreParentPolicy.wholeDisk(forStore: "disk0s2", diskutilInfo: "Device Identifier: disk0s2\nPart of Whole: /dev/disk0") == nil, "parent invalid path denied")
check(PhysicalStoreParentPolicy.wholeDisk(forStore: "disk0s2", diskutilInfo: "Device Identifier: disk0s2\nPart of Whole: disk0s9") == nil, "parent nested partition denied")
check(PhysicalStoreParentPolicy.wholeDisk(forStore: "disk0", diskutilInfo: "Device Identifier: disk0\nPart of Whole: disk0") == nil, "parent whole device is not store")


let inventorySample: [String: Any] = ["AllDisksAndPartitions": [
    ["DeviceIdentifier": "disk0", "Partitions": [
        ["DeviceIdentifier": "disk0s1"],
        ["DeviceIdentifier": "disk0s2"],
        ["DeviceIdentifier": "disk0s3"]
    ]],
    ["DeviceIdentifier": "disk3", "APFSVolumes": [
        ["DeviceIdentifier": "disk3s1", "MountPoint": "/Volumes/Internal"]
    ]],
    ["DeviceIdentifier": "disk5", "Partitions": [
        ["DeviceIdentifier": "disk5s1"],
        ["DeviceIdentifier": "disk5s2"]
    ]]
]]
let parsedInventory = DiskPartitionInventoryPolicy.parse(inventorySample)
check(parsedInventory?.wholeDisks == ["disk0", "disk3", "disk5"], "inventory whole disk candidates")
check(parsedInventory?.entries.count == 6, "inventory includes physical partitions and APFS volume")
check(parsedInventory?.entries.contains(where: { $0.id == "disk0s1" && $0.mountPoint == nil }) == true, "inventory includes unmounted EFI partition")
check(parsedInventory?.entries.contains(where: { $0.id == "disk3s1" && $0.mountPoint == "/Volumes/Internal" }) == true, "inventory includes mounted APFS volume")
check(DiskPartitionInventoryPolicy.parse([:]) == nil, "inventory missing list denied")
check(DiskPartitionInventoryPolicy.parse(["AllDisksAndPartitions": [String]()]) == nil, "inventory invalid list denied")
check(DiskPartitionInventoryPolicy.parse(["AllDisksAndPartitions": [
    ["DeviceIdentifier": "disk0"], ["DeviceIdentifier": "disk0"]
]]) == nil, "inventory duplicate root denied")
check(DiskPartitionInventoryPolicy.parse(["AllDisksAndPartitions": [
    ["DeviceIdentifier": "disk0", "Partitions": [["DeviceIdentifier": "disk0s2"], ["DeviceIdentifier": "disk0s2"]]]
]]) == nil, "inventory duplicate partition denied")
check(DiskPartitionInventoryPolicy.parse(["AllDisksAndPartitions": [
    ["DeviceIdentifier": "disk0", "Partitions": [["DeviceIdentifier": "disk5s2"]]]
]]) == nil, "inventory foreign partition denied")
check(DiskPartitionInventoryPolicy.parse(["AllDisksAndPartitions": [
    ["DeviceIdentifier": "disk0", "Partitions": "invalid"]
]]) == nil, "inventory malformed partition collection denied")
check(DiskPartitionInventoryPolicy.parse(["AllDisksAndPartitions": [
    ["DeviceIdentifier": "disk0", "Partitions": [["DeviceIdentifier": "disk0s1", "MountPoint": 14]]]
]]) == nil, "inventory invalid mount type denied")
let detailedInventory = DiskPartitionInventoryPolicy.parse(["AllDisksAndPartitions": [
    ["DeviceIdentifier": "disk5", "Partitions": [["DeviceIdentifier": "disk5s2", "Content": "Apple_HFS", "VolumeName": "Foto", "VolumeUUID": "A"]]],
    ["DeviceIdentifier": "disk6", "APFSPhysicalStores": [["DeviceIdentifier": "disk5s3"]]],
    ["DeviceIdentifier": "disk7", "Content": "", "VolumeName": "Film", "MountPoint": "/Volumes/Film"]
]])
check(detailedInventory?.entries.first == .init(containerID: "disk5", id: "disk5s2", kind: .partition, mountPoint: nil,
                                                content: "Apple_HFS", name: "Foto", uuid: "A"), "inventory keeps type, name and identifier")
check(detailedInventory?.physicalStores == ["disk6": ["disk5s3"]], "inventory APFS physical stores")
check(detailedInventory?.entries.last == .init(containerID: "disk7", id: "disk7", kind: .wholeDisk, mountPoint: "/Volumes/Film", name: "Film"),
      "inventory disk without partitions")
check([[["DeviceIdentifier": "x"]], [[String: String]](), "disk5s3"].allSatisfy { (stores: Any) in
    DiskPartitionInventoryPolicy.parse(["AllDisksAndPartitions": [["DeviceIdentifier": "disk6", "APFSPhysicalStores": stores]]]) == nil
}, "inventory malformed physical stores denied")


// Ruoli da "diskutil apfs list -plist": ogni contenitore con la sua partizione e i suoi volumi.
func apfsReport(_ containers: [(id: String, store: String, volumes: [(String, Any?)])]) -> [String: Any] {
    ["Containers": containers.map { container -> [String: Any] in
        ["ContainerReference": container.id, "PhysicalStores": [["DeviceIdentifier": container.store]],
         "Volumes": container.volumes.map { ["DeviceIdentifier": $0.0, "Roles": $0.1].compactMapValues { $0 } }]
    }]
}
func apfsRoles(_ plist: [String: Any]) -> [String: APFSVolumeRole]? {
    APFSContainerTopologyPolicy.parse(plist: plist)?.reduce(into: [:]) { $0.merge($1.volumeRoles) { _, new in new } }
}
let observedRoles = apfsRoles(apfsReport([
    ("disk3", "disk0s3", [("disk3s1", [String]())]),
    ("disk4", "disk0s2", [("disk4s1", ["System"]), ("disk4s2", ["Preboot"]), ("disk4s3", ["Recovery"]),
                          ("disk4s5", ["Data"]), ("disk4s6", ["VM"])]),
    ("disk6", "disk5s2", [("disk6s1", ["Backup"])])
]))
check(observedRoles?.count == 7, "apfs roles seven identified")
check(observedRoles?["disk6s1"]?.isTimeMachineRelated == true, "apfs role Backup protects Time Machine")
check(observedRoles?["disk4s1"] == .system, "apfs role System")
check(observedRoles?["disk4s2"] == .preboot, "apfs role Preboot")
check(observedRoles?["disk4s3"] == .recovery, "apfs role Recovery")
check(observedRoles?["disk4s5"] == .data, "apfs role Data")
check(observedRoles?["disk4s6"] == .vm, "apfs role VM")
check(observedRoles?["disk3s1"] == .noSpecificRole, "apfs unassigned role retained")
check(observedRoles?["disk4s5"]?.isTimeMachineRelated == false, "apfs Data not a Time Machine role")
func oneVolume(_ id: String, _ roles: Any?) -> [String: APFSVolumeRole]? { apfsRoles(apfsReport([("disk8", "disk7s2", [(id, roles)])])) }
check(oneVolume("disk8s1", ["Sidecar"])?["disk8s1"]?.isTimeMachineRelated == true, "apfs Sidecar protected")
check(oneVolume("disk8s1", ["Unrecognized New Role"])?["disk8s1"] == .unknown, "apfs unknown role preserved")
check(oneVolume("disk8s1", ["Data", "Backup"])?["disk8s1"] == .backup, "apfs Backup prevails over other roles")
check(oneVolume("disk8s1", ["Data", "New"])?["disk8s1"] == .unknown, "apfs unknown among several roles preserved")
check(["Update", "xART", "Hardware", "Installer", "Enterprise"].allSatisfy { oneVolume("disk8s1", [$0])?["disk8s1"] == .otherSystem },
      "apfs documented service roles recognized")
check(oneVolume("disk8s1", "Backup")?["disk8s1"] == .unknown && oneVolume("disk8s1", nil)?["disk8s1"] == .unknown, "apfs malformed role is unknown")
check(oneVolume("../disk8s1", ["Backup"]) == nil, "apfs malformed identifier denied")
check(oneVolume("disk9s1", ["Backup"]) == nil, "apfs volume of another container denied")
check(apfsRoles([:]) == nil && apfsRoles(["Containers": "x"]) == nil, "apfs unexpected report denied")
check(apfsRoles(apfsReport([("disk8", "disk7s2", [("disk8s1", ["Backup"]), ("disk8s1", ["Backup"])])])) == nil, "apfs duplicate role denied")
check(apfsRoles(apfsReport([("disk8", "disk7s2", []), ("disk9", "disk7s2", [])])) == nil, "apfs store shared by two containers denied")


check(APFSRolePolicy.isTimeMachine(mountListed: false, bsdName: "disk6s1", roles: observedRoles ?? [:]), "apfs fallback when tmutil fails")
check(APFSRolePolicy.isTimeMachine(mountListed: true, bsdName: nil, roles: [:]), "tmutil fallback when APFS unavailable")
check(!APFSRolePolicy.isTimeMachine(mountListed: false, bsdName: "disk4s5", roles: observedRoles ?? [:]), "apfs Data not Time Machine")
check(!APFSRolePolicy.isTimeMachine(mountListed: false, bsdName: nil, roles: observedRoles ?? [:]), "apfs unknown BSD not Time Machine")
check(APFSRolePolicy.isTimeMachine(mountListed: false, bsdName: "disk8s1", roles: ["disk8s1": .sidecar]), "apfs Sidecar fallback when tmutil fails")


func simulatedUnmount(ejectable: Bool = true, protected: Bool = false, whole: Bool = true,
                      identity: Bool = true, complete: Bool = true) -> Bool {
    UnmountAuthorizationPolicy.permitsUnmount(
        isEjectable: ejectable, isProtected: protected, wholeDisk: whole,
        identityVerified: identity, fullPhysicalInventoryVerified: complete)
}
check(simulatedUnmount(), "unmount verified whole disk allowed")
check(simulatedUnmount(whole: false, complete: false), "unmount verified single volume allowed")
check(!simulatedUnmount(ejectable: false) && !simulatedUnmount(ejectable: false, whole: false), "unmount non ejectable denied")
check(!simulatedUnmount(protected: true) && !simulatedUnmount(protected: true, whole: false), "unmount protected target denied")
check(!simulatedUnmount(identity: false) && !simulatedUnmount(whole: false, identity: false), "unmount unknown identity denied")
check(!simulatedUnmount(complete: false), "unmount incomplete whole disk denied")


let measured = ProcessResourceSample.parse("1 |   0,0 48592 00:03")
check(measured == nil, "resource rejects decorated report line")
let sampleCPU = ProcessResourceSample.parse("  0,0 48592 00:03\n")
check(sampleCPU?.cpuPercent == 0, "resource italian CPU decimal comma")
check(sampleCPU?.rssKiB == 48592, "resource RSS KiB")
check(sampleCPU?.elapsed == "00:03", "resource uptime mm:ss")
check(ProcessResourceSample.parse("12.5 49184 01:03")?.cpuPercent == 12.5, "resource english CPU decimal dot")
check(ProcessResourceSample.parse("125.3 49184 01:03:07")?.cpuPercent == 125.3, "resource multicore CPU above 100 percent")
check(ProcessResourceSample.parse("0.0 46000 5-02:03:04")?.elapsed == "5-02:03:04", "resource multi-day uptime")
check(ProcessResourceSample.parse("0.0 -1 00:01") == nil, "resource negative RSS denied")
check(ProcessResourceSample.parse("-0.1 100 00:01") == nil, "resource negative CPU denied")
check(ProcessResourceSample.parse("nan 100 00:01") == nil, "resource NaN CPU denied")
check(ProcessResourceSample.parse("0.0 100 invalid") == nil, "resource invalid uptime denied")
check(ProcessResourceSample.parse("0.0 100") == nil, "resource incomplete sample denied")
check(ProcessResourceSample.parse("0.0 a100 00:01") == nil, "resource malformed RSS denied")


let idleSample = ProcessResourceSample.parse("0.0 72500 00:23")!
let cpuWarningSample = ProcessResourceSample.parse("60.0 72500 00:24")!
let cpuCriticalSample = ProcessResourceSample.parse("125.0 72500 00:25")!
var resourceHealth = ResourceHealthPolicy()
check(resourceHealth.evaluate(idleSample) == ResourceHealth(cpu: .normal, memory: .normal),
      "footer ordinary values stay neutral")
check(resourceHealth.evaluate(cpuWarningSample).cpu == .normal, "footer first CPU spike remains neutral")
check(resourceHealth.evaluate(cpuWarningSample).cpu == .normal, "footer second CPU spike remains neutral")
check(resourceHealth.evaluate(cpuWarningSample).cpu == .warning, "footer sustained CPU warning")
resourceHealth.reset()
check(resourceHealth.evaluate(cpuCriticalSample).cpu == .normal, "footer first multicore spike neutral")
check(resourceHealth.evaluate(cpuCriticalSample).cpu == .normal, "footer second multicore spike neutral")
check(resourceHealth.evaluate(cpuCriticalSample).cpu == .critical, "footer persistent CPU critical")
check(resourceHealth.evaluate(idleSample).cpu == .normal, "footer CPU recovers immediately")
check(resourceHealth.evaluate(ProcessResourceSample.parse("0 262144 00:23")!).memory == .warning,
      "footer RSS 256 MiB warning")
check(resourceHealth.evaluate(ProcessResourceSample.parse("0 524288 00:23")!).memory == .critical,
      "footer RSS 512 MiB critical")
check(resourceHealth.evaluate(ProcessResourceSample.parse("0 262143 00:23")!).memory == .normal,
      "footer memory threshold strict")
resourceHealth.reset()
check(resourceHealth.evaluate(cpuCriticalSample).cpu == .normal,
      "footer reset clears previous persistence")
check(ResourceSeverity.normal.symbol == "" && ResourceSeverity.warning.symbol == "!" &&
      ResourceSeverity.critical.symbol == "!!", "footer warning/critical not color only")
check(resourceHealth.evaluate(ProcessResourceSample.parse("0 72500 00:23")!).memory == .normal,
      "footer real 70.8 MiB RSS neutral")


let apfsTopologyExample = """
|   APFS Container Reference:     disk3
|   |   APFS Physical Store Disk:   disk0s3
|       APFS Volume Disk (Role):   disk3s1 (No specific role)
|   APFS Container Reference:     disk4
|   |   APFS Physical Store Disk:   disk0s2
|   |   APFS Volume Disk (Role):   disk4s1 (System)
|   |   APFS Volume Disk (Role):   disk4s2 (Preboot)
|   |   APFS Volume Disk (Role):   disk4s3 (Recovery)
|   |   APFS Volume Disk (Role):   disk4s5 (Data)
|       APFS Volume Disk (Role):   disk4s6 (VM)
    APFS Container Reference:     disk6
    |   APFS Physical Store Disk:   disk5s2
        APFS Volume Disk (Role):   disk6s1 (Backup)
"""
let apfsGroups = APFSContainerTopologyPolicy.parse(apfsTopologyExample)
check(apfsGroups?.count == 3, "topology three APFS containers")
check(apfsGroups?.first?.physicalStoreIDs == Set(["disk0s3"]), "topology Internal store evidence")
check(apfsGroups?.last?.physicalStoreIDs == Set(["disk5s2"]), "topology USB store evidence")
check(apfsGroups?.last?.volumeRoles["disk6s1"] == .backup, "topology Backup role evidence")

let apfsInventoryExample: [String: Any] = ["AllDisksAndPartitions": [
    ["DeviceIdentifier": "disk0", "Partitions": [
        ["DeviceIdentifier": "disk0s2"], ["DeviceIdentifier": "disk0s3"]
    ]],
    ["DeviceIdentifier": "disk3", "APFSVolumes": [
        ["DeviceIdentifier": "disk3s1"]
    ]],
    ["DeviceIdentifier": "disk4", "APFSVolumes": [
        ["DeviceIdentifier": "disk4s1"], ["DeviceIdentifier": "disk4s2"],
        ["DeviceIdentifier": "disk4s3"], ["DeviceIdentifier": "disk4s5"],
        ["DeviceIdentifier": "disk4s6"]
    ]],
    ["DeviceIdentifier": "disk5", "Partitions": [
        ["DeviceIdentifier": "disk5s2"]
    ]],
    ["DeviceIdentifier": "disk6", "APFSVolumes": [
        ["DeviceIdentifier": "disk6s1"]
    ]]
]]
let apfsInventory = DiskPartitionInventoryPolicy.parse(apfsInventoryExample)!
let apfsStoreInfo: [String: String] = [
    "disk0s2": "Device Identifier: disk0s2\nPart of Whole: disk0",
    "disk0s3": "Device Identifier: disk0s3\nPart of Whole: disk0",
    "disk5s2": "Device Identifier: disk5s2\nPart of Whole: disk5"
]
let linkedTopology = APFSContainerTopologyPolicy.resolve(
    apfsGroups ?? [], inventory: apfsInventory, diskutilInfoByStore: apfsStoreInfo)
check(linkedTopology?.count == 3, "topology three verified physical links")
check(linkedTopology?.filter { $0.wholeDiskIDs == Set(["disk0"]) }.count == 2,
      "topology system and Internal share physical disk0")
check(linkedTopology?.last?.wholeDiskIDs == Set(["disk5"]), "topology Backup belongs to USB disk5")
check(linkedTopology?.last?.hasProtectedRole == true, "topology Backup protects physical drive")
check(linkedTopology?.first?.hasProtectedRole == false, "topology no specific role not falsely labeled")
check(APFSContainerTopologyPolicy.resolve(
    apfsGroups ?? [], inventory: apfsInventory, diskutilInfoByStore: ["disk0s2": apfsStoreInfo["disk0s2"]!]) == nil,
    "topology missing parent evidence denied")
check(APFSContainerTopologyPolicy.parse("") == nil, "topology empty report denied")
check(APFSContainerTopologyPolicy.parse("APFS Physical Store Disk: disk5s2") == nil,
      "topology orphan store denied")
check(APFSContainerTopologyPolicy.parse("APFS Container Reference: disk6") == nil,
      "topology missing store denied")
check(APFSContainerTopologyPolicy.parse(
    "APFS Container Reference: disk6\nAPFS Physical Store Disk: disk5s2\nAPFS Container Reference: disk6\nAPFS Physical Store Disk: disk5s3") == nil,
    "topology duplicate container denied")
check(APFSContainerTopologyPolicy.parse(
    "APFS Container Reference: disk6\nAPFS Physical Store Disk: disk5s2\nAPFS Physical Store Disk: disk5s2") == nil,
    "topology duplicate store denied")
check(APFSContainerTopologyPolicy.parse(
    "APFS Container Reference: disk6\nAPFS Physical Store Disk: disk5s2\nAPFS Volume Disk (Role): disk6s1 (Backup)\nAPFS Volume Disk (Role): disk6s1 (Backup)") == nil,
    "topology duplicate APFS volume denied")
check(APFSContainerTopologyPolicy.parse(
    "APFS Container Reference: disk6\nAPFS Physical Store Disk: disk5s2\nAPFS Volume Disk (Role): disk4s1 (System)") == nil,
    "topology foreign container volume denied")
check(APFSContainerTopologyPolicy.resolve(
    apfsGroups ?? [], inventory: apfsInventory,
    diskutilInfoByStore: apfsStoreInfo.merging(["disk5s2": "Device Identifier: disk5s2\nPart of Whole: disk0"]) { _, n in n }) == nil,
    "topology contradictory hardware parent denied")
check(APFSContainerTopologyPolicy.parse(
    "APFS Container Reference: disk9\nAPFS Physical Store Disk: disk7s2\nAPFS Volume Disk (Role): disk9s1 (FutureRole)"
)?.first?.volumeRoles["disk9s1"] == .unknown,
    "topology future role is unknown and not silently ignored")
check(APFSContainerTopologyPolicy.parse(
    "APFS Container Reference: disk9\nAPFS Physical Store Disk: disk7s2\nAPFS Volume Disk (Role): disk9s1 (FutureRole)"
).map { $0[0].volumeRoles.values.contains { $0 != .noSpecificRole } } == true,
    "topology unknown future role treated as protected")


let fullProtection = APFSContainerTopologyPolicy.protectedWholeDiskIDs(in: linkedTopology ?? [])
check(fullProtection == Set(["disk0", "disk5"]),
      "topology physical protection is union of all container roles")
let siblingLinks = (linkedTopology ?? []).filter { $0.wholeDiskIDs == Set(["disk0"]) }
check(siblingLinks.count == 2 && APFSContainerTopologyPolicy.protectedWholeDiskIDs(in: siblingLinks) == Set(["disk0"]),
      "topology Internal inherits physical sibling protection")
check(APFSContainerTopologyPolicy.protectedWholeDiskIDs(in: (linkedTopology ?? []).filter { $0.containerID == "disk3" }).isEmpty,
      "topology no-role container alone cannot prove hardware safety")
check(APFSContainerTopologyPolicy.containsBackupRole(in: linkedTopology ?? []),
      "topology backup observed in full fixture")
let withoutBackup = (linkedTopology ?? []).filter { $0.containerID != "disk6" }
check(!APFSContainerTopologyPolicy.containsBackupRole(in: withoutBackup),
      "topology missing backup in snapshot is reported")
check(APFSContainerTopologyPolicy.protectedWholeDiskIDs(in: withoutBackup) == Set(["disk0"]),
      "topology absence of backup does not erase System protection")
check(APFSContainerTopologyPolicy.unresolvedRootIDs(inventory: apfsInventory, links: linkedTopology ?? []).isEmpty,
      "topology fully correlated fixture has no unresolved roots")
check(APFSContainerTopologyPolicy.unresolvedRootIDs(inventory: apfsInventory, links: withoutBackup) == ["disk5", "disk6"],
      "topology absent snapshot leaves unmatched USB parent and container")
check(APFSContainerTopologyPolicy.unlinkedPartitionIDs(inventory: apfsInventory, links: withoutBackup) == ["disk5s2"],
      "topology absent backup store remains an unmatched partition")
let inventoryWithEFI = DiskPartitionInventoryPolicy.parse(["AllDisksAndPartitions": [
    ["DeviceIdentifier": "disk0", "Partitions": [
        ["DeviceIdentifier": "disk0s1"], ["DeviceIdentifier": "disk0s2"], ["DeviceIdentifier": "disk0s3"]
    ]],
    ["DeviceIdentifier": "disk3", "APFSVolumes": [["DeviceIdentifier": "disk3s1"]]],
    ["DeviceIdentifier": "disk4", "APFSVolumes": [["DeviceIdentifier": "disk4s1"], ["DeviceIdentifier": "disk4s2"],
                                                    ["DeviceIdentifier": "disk4s3"], ["DeviceIdentifier": "disk4s5"],
                                                    ["DeviceIdentifier": "disk4s6"]]]
]])!
check(APFSContainerTopologyPolicy.unlinkedPartitionIDs(inventory: inventoryWithEFI, links: siblingLinks) == ["disk0s1"],
      "topology EFI-like sibling partition remains explicitly unclassified")
check(APFSContainerTopologyPolicy.unresolvedRootIDs(inventory: apfsInventory, links: []).count == 5,
      "topology empty mapping does not imply devices absent")

// Time Machine a tre stati: una lettura fallita non deve mai valere come "non protetto".
func protection(_ fileSystem: String?, bsd: String? = "disk8s1", network: Bool = false,
                destinations: Set<String>? = [], networkDestinations: [String] = [],
                roles: [String: APFSVolumeRole]? = observedRoles, backupFolder: Bool? = nil,
                source: String? = "//nas.local/Foto") -> TimeMachineProtection {
    APFSRolePolicy.protection(mountPath: "/Volumes/Esempio", bsdName: bsd, fileSystem: fileSystem, isNetwork: network,
                              destinations: destinations.map { TimeMachineDestinations(mounts: $0, networkURLs: networkDestinations) },
                              roles: roles, hasBackupFolder: backupFolder, networkSource: source)
}
check(TimeMachineProtection.unknown.blocksEjection && TimeMachineProtection.protected.blocksEjection
    && !TimeMachineProtection.notProtected.blocksEjection, "tm unknown blocks like protected")

// APFS: decide il ruolo del singolo volume.
check(protection("apfs", bsd: "disk6s1") == .protected, "tm apfs Backup role protected")
check(protection("apfs", bsd: "disk6s1", destinations: nil) == .protected, "tm apfs Backup role protected without tmutil")
check(protection("apfs", bsd: "disk3s1") == .notProtected, "tm apfs without backup role not protected")
check(protection("apfs", bsd: "disk3s1", destinations: nil) == .unknown, "tm apfs unknown when tmutil fails")
check(protection("apfs", bsd: "disk9s9") == .unknown, "tm apfs missing from report unknown")
check(protection("apfs", bsd: nil) == .unknown, "tm apfs without BSD name unknown")
check(protection("apfs", bsd: "disk4s1s1") == .notProtected, "tm apfs startup snapshot inherits System role")
check(protection("apfs", bsd: "disk6s1s1") == .protected, "tm apfs snapshot inherits Backup role")

// Un ruolo non riconosciuto riguarda solo quel volume; un report illeggibile tutti i volumi APFS.
let partlyReadable = apfsRoles(apfsReport([
    ("disk3", "disk0s3", [("disk3s1", [String]())]),
    ("disk5", "disk7s2", [("disk5s1", ["Ruolo (nuovo)"]), ("disk5s2", nil), ("disk5s3", ["Unrecognized New Role"])]),
    ("disk6", "disk8s2", [("disk6s1", ["Backup"])])
]))
check(partlyReadable?.count == 5, "tm unreadable role keeps the other volumes")
check(["disk5s1", "disk5s2", "disk5s3"].allSatisfy { protection("apfs", bsd: $0, roles: partlyReadable) == .unknown },
      "tm unrecognized role makes that volume unknown")
check(protection("apfs", bsd: "disk3s1", roles: partlyReadable) == .notProtected, "tm unrecognized role leaves sibling not protected")
check(protection("apfs", bsd: "disk6s1", roles: partlyReadable) == .protected, "tm unrecognized role leaves Backup protected")
check(["disk3s1", "disk4s5", "disk6s1"].allSatisfy { protection("apfs", bsd: $0, roles: nil) == .unknown },
      "tm unreadable report makes every apfs volume unknown")

// Altri file system: l'assenza dall'elenco APFS non conta, nemmeno se il report è illeggibile.
check(protection("hfs") == .unknown, "tm HFS+ unknown when it cannot be read")
check(protection("hfs", backupFolder: false) == .notProtected, "tm HFS+ without backup folder not protected")
check(protection("hfs", backupFolder: true) == .protected && protection("hfs", destinations: nil, backupFolder: true) == .protected,
      "tm HFS+ backup folder protected")
check(protection("hfs", destinations: nil, backupFolder: false) == .unknown, "tm HFS+ unknown when tmutil fails")
check(protection("hfs", destinations: ["/Volumes/Esempio"], backupFolder: false) == .protected, "tm new HFS+ destination protected")
check(protection("hfs", destinations: ["/Volumes/Esempio"]) == .protected, "tm HFS+ destination protected")
check(["exfat", "msdos", "ntfs", "ExFAT"].allSatisfy { protection($0) == .notProtected && protection($0, roles: nil) == .notProtected },
      "tm exFAT FAT NTFS not protected")
check(["udf", "cd9660"].allSatisfy { protection($0) == .notProtected && protection($0, roles: nil) == .notProtected },
      "tm optical file systems not protected")
check(protection("exfat", destinations: nil) == .unknown, "tm exFAT unknown when tmutil fails")
check(["ufsd_NTFS", "ext4", "fuse-t", "tuxera_ntfs"].allSatisfy { protection($0) == .notProtected }, "tm other mounted formats not protected")
check(protection("ufsd_NTFS", destinations: ["/Volumes/Esempio"]) == .protected, "tm other format listed by tmutil protected")
check(protection("ufsd_NTFS", destinations: nil) == .unknown, "tm other format unknown when tmutil fails")
check(protection(nil) == .unknown && protection("") == .unknown, "tm missing format unknown")
check(["acfs", "ACFS", "Xsan"].allSatisfy { protection($0) == .unknown }, "tm Xsan unknown")
check(["ufsd_HFS", "apfs2"].allSatisfy { protection($0, backupFolder: false) == .unknown }, "tm unseen variant of a backup format unknown")

// Immagini disco: valgono le regole del loro file system.
check(protection("apfs", bsd: "disk9s1", roles: ["disk9s1": .noSpecificRole]) == .notProtected, "tm APFS disk image not protected")
check(protection("apfs", bsd: "disk9s1", roles: ["disk9s1": .backup]) == .protected, "tm APFS backup image protected")

// Rete: nessun ruolo APFS da leggere, conta solo tmutil.
check(protection(nil, bsd: nil, network: true) == .notProtected
    && protection(nil, bsd: nil, network: true, roles: nil) == .notProtected, "tm network volume not protected")
check(protection(nil, bsd: nil, network: true, destinations: ["/Volumes/Esempio"]) == .protected, "tm network destination protected")
check(protection(nil, bsd: nil, network: true, destinations: nil) == .unknown, "tm network unknown when tmutil fails")

func networkShare(_ destination: String, _ source: String? = "//nas.local/Foto") -> TimeMachineProtection {
    protection(nil, bsd: nil, network: true, networkDestinations: [destination], source: source)
}
check(networkShare("smb://nas.local/Foto") == .protected && networkShare("smb://altro-nome/foto/") == .protected,
      "tm unmounted network destination protects the same share on any server name")
check(networkShare("afp://nas/Archivio%20Casa", "//nas.altro.local/Archivio%20Casa") == .protected, "tm share names with spaces match")
check(networkShare("smb://nas.local/Backup") == .notProtected, "tm other share not protected")
check(networkShare("") == .unknown && networkShare("smb://nas.local") == .unknown && networkShare("smb://nas/Backup", nil) == .unknown,
      "tm unreadable share is unknown")

// Lettura di "tmutil destinationinfo -X".
func tmutilReport(_ plist: Any) -> TimeMachineDestinations? {
    APFSRolePolicy.timeMachineDestinations(fromPlist: try! PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0))
}
func tmutilMounts(_ plist: Any) -> Set<String>? { tmutilReport(plist)?.mounts }
check(tmutilReport([String: Any]()) == TimeMachineDestinations(), "tmutil no destinations is a valid empty answer")
check(tmutilMounts(["Destinations": [["Name": "A", "MountPoint": "/Volumes/A"], ["Name": "B"]]]) == ["/Volumes/A"],
      "tmutil unmounted destination has no mount point")
check(tmutilMounts(["Altro": 1]) == nil && tmutilMounts(["Destinations": "x"]) == nil
    && tmutilMounts(["Destinations": [["MountPoint": 14]]]) == nil && tmutilMounts(["x"]) == nil, "tmutil unexpected format denied")
check(APFSRolePolicy.timeMachineDestinations(fromPlist: Data()) == nil, "tmutil empty output denied")
check(tmutilReport(["Destinations": [["Kind": "Network", "URL": "smb://nas/Backup"], ["Kind": "Local"], ["Kind": "Network"]]])
    == TimeMachineDestinations(networkURLs: ["smb://nas/Backup", ""]), "tmutil network destinations kept without a mount point")
check(tmutilReport(["Destinations": [["Kind": "Network", "URL": 3]]]) == nil, "tmutil invalid address denied")
check(tmutilReport(["Destinations": [["Kind": "Nuovo"]]])?.networkURLs == [""]
    && tmutilReport(["Destinations": [["Kind": "Nuovo", "MountPoint": "/Volumes/A"]]])?.networkURLs == [], "tmutil unknown unmounted destination counts as network")

runVersionTests()
runMenuStateTests()
runEjectionTests()
