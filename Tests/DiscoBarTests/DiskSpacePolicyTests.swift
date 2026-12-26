import XCTest
@testable import DiscoBar

final class DiskSpacePolicyTests: XCTestCase {
    func testCapacityBounds() {
        XCTAssertEqual(DiskSpacePolicy.availableBytes(total: 100, reportedFree: -10), 0)
        XCTAssertEqual(DiskSpacePolicy.availableBytes(total: 100, reportedFree: 200), 100)
        XCTAssertEqual(DiskSpacePolicy.availableBytes(total: 100, reportedFree: 42), 42)
        XCTAssertEqual(DiskSpacePolicy.freeFraction(total: 0, free: 100), 1)
    }

    func testAlertThresholdAndEligibility() {
        XCTAssertTrue(DiskSpacePolicy.isLow(total: 100, free: 9, threshold: 10, eligible: true))
        XCTAssertFalse(DiskSpacePolicy.isLow(total: 100, free: 10, threshold: 10, eligible: true))
        XCTAssertFalse(DiskSpacePolicy.isLow(total: 100, free: 5, threshold: 10, eligible: false))
        XCTAssertFalse(DiskSpacePolicy.isLow(total: 100, free: 5, threshold: 0, eligible: true))
    }

    func testHysteresis() {
        XCTAssertTrue(DiskSpacePolicy.keepAlert(previouslyAlerted: true, low: false, freeFraction: 0.11, threshold: 10))
        XCTAssertFalse(DiskSpacePolicy.keepAlert(previouslyAlerted: true, low: false, freeFraction: 0.12, threshold: 10))
        XCTAssertFalse(DiskSpacePolicy.keepAlert(previouslyAlerted: true, low: false, freeFraction: 0.01, threshold: 0))
    }
    func testBulkEjectSafetyPolicy() {
        XCTAssertTrue(EjectionSafetyPolicy.eligibleForBulkEject(isEjectable: true, isTimeMachine: false, isSupportedKind: true))
        XCTAssertFalse(EjectionSafetyPolicy.eligibleForBulkEject(isEjectable: true, isTimeMachine: true, isSupportedKind: true))
        XCTAssertFalse(EjectionSafetyPolicy.eligibleForBulkEject(isEjectable: false, isTimeMachine: false, isSupportedKind: true))
        XCTAssertFalse(EjectionSafetyPolicy.eligibleForBulkEject(isEjectable: true, isTimeMachine: false, isSupportedKind: false))
    }

    func testPhysicalEjectionPolicy() {
        let system = PhysicalEjectionVolume(id: "System", physicalDiskIDs: ["disk0"], isLocal: true, isEjectable: false, isProtected: true)
        let data = PhysicalEjectionVolume(id: "Internal", physicalDiskIDs: ["disk0"], isLocal: true, isEjectable: false, isProtected: true)
        let backup = PhysicalEjectionVolume(id: "Backup", physicalDiskIDs: ["disk5"], isLocal: true, isEjectable: true, isProtected: true)
        let usb = PhysicalEjectionVolume(id: "USB media", physicalDiskIDs: ["disk7"], isLocal: true, isEjectable: true, isProtected: false)
        let inventory = [system, data, backup, usb]
        XCTAssertTrue(PhysicalEjectionPolicy.permitsWholeDiskEject(targetID: "USB media", inventory: inventory, inventoryIsComplete: true))
        XCTAssertFalse(PhysicalEjectionPolicy.permitsWholeDiskEject(targetID: "Backup", inventory: inventory, inventoryIsComplete: true))
        XCTAssertFalse(PhysicalEjectionPolicy.permitsWholeDiskEject(targetID: "Internal", inventory: inventory, inventoryIsComplete: true))
        XCTAssertFalse(PhysicalEjectionPolicy.permitsWholeDiskEject(targetID: "USB media", inventory: inventory + [
            PhysicalEjectionVolume(id: "TM sibling", physicalDiskIDs: ["disk7"], isLocal: true, isEjectable: true, isProtected: true)
        ], inventoryIsComplete: true))
        XCTAssertFalse(PhysicalEjectionPolicy.permitsWholeDiskEject(targetID: "USB media", inventory: inventory + [
            PhysicalEjectionVolume(id: "unknown", physicalDiskIDs: nil, isLocal: true, isEjectable: true, isProtected: false)
        ], inventoryIsComplete: true))
    }

    func testPhysicalInventoryIncompleteIsDenied() {
        let external = PhysicalEjectionVolume(id: "usb", physicalDiskIDs: ["disk9"], isLocal: true, isEjectable: true, isProtected: false)
        XCTAssertFalse(PhysicalEjectionPolicy.permitsWholeDiskEject(targetID: "usb", inventory: [external]))
    }

    func testAPFSPhysicalStoreDecoding() {
        XCTAssertEqual(APFSPhysicalStorePolicy.storeIDs(from: ["APFSPhysicalStores": [["APFSPhysicalStore": "disk0s2"]]]),
                       Set(["disk0s2"]))
        XCTAssertEqual(APFSPhysicalStorePolicy.storeIDs(from: ["APFSPhysicalStores": [["APFSPhysicalStore": "disk5s2"]]]),
                       Set(["disk5s2"]))
        XCTAssertNil(APFSPhysicalStorePolicy.storeIDs(from: [:]))
        XCTAssertNil(APFSPhysicalStorePolicy.storeIDs(from: ["APFSPhysicalStores": [["APFSPhysicalStore": "../disk0s2"]]]))
    }


    func testPhysicalStoreParentEvidence() {
        let internalText = "Device Identifier: disk0s2\nPart of Whole: disk0\nProtocol: Apple Fabric"
        let backupText = "Device Identifier: disk5s2\nPart of Whole: disk5\nProtocol: USB"
        XCTAssertEqual(PhysicalStoreParentPolicy.wholeDisk(forStore: "disk0s2", diskutilInfo: internalText), "disk0")
        XCTAssertEqual(PhysicalStoreParentPolicy.wholeDisk(forStore: "disk5s2", diskutilInfo: backupText), "disk5")
        XCTAssertEqual(PhysicalStoreParentPolicy.wholeDisks(
            forStores: ["disk0s2", "disk5s2"],
            infoByStore: ["disk0s2": internalText, "disk5s2": backupText]
        ), Set(["disk0", "disk5"]))
        XCTAssertNil(PhysicalStoreParentPolicy.wholeDisks(
            forStores: ["disk0s2", "disk5s2"], infoByStore: ["disk0s2": internalText]
        ))
        XCTAssertNil(PhysicalStoreParentPolicy.wholeDisk(
            forStore: "disk0s2", diskutilInfo: "Device Identifier: disk0s2\nPart of Whole: disk5"
        ))
        XCTAssertNil(PhysicalStoreParentPolicy.wholeDisk(
            forStore: "disk0s2", diskutilInfo: "Device Identifier: disk0s2\nPart of Whole: disk0\nPart of Whole: disk0"
        ))
    }

    func testReadOnlyDiskPartitionInventory() {
        let example: [String: Any] = ["AllDisksAndPartitions": [
            ["DeviceIdentifier": "disk0", "Partitions": [
                ["DeviceIdentifier": "disk0s1"], ["DeviceIdentifier": "disk0s2"]
            ]],
            ["DeviceIdentifier": "disk4", "APFSVolumes": [
                ["DeviceIdentifier": "disk4s1", "MountPoint": "/"]
            ]]
        ]]
        let result = DiskPartitionInventoryPolicy.parse(example)
        XCTAssertEqual(result?.wholeDisks, ["disk0", "disk4"])
        XCTAssertTrue(result?.entries.contains(where: { $0.id == "disk0s1" && $0.mountPoint == nil }) == true)
        XCTAssertTrue(result?.entries.contains(where: { $0.id == "disk4s1" && $0.mountPoint == "/" }) == true)
        XCTAssertNil(DiskPartitionInventoryPolicy.parse(["AllDisksAndPartitions": [
            ["DeviceIdentifier": "disk0", "Partitions": [["DeviceIdentifier": "disk7s2"]]]
        ]]))
    }

    func testAPFSBackupRoleClassification() {
        let report = """
        | APFS Volume Disk (Role): disk3s1 (No specific role)
        | APFS Volume Disk (Role): disk4s1 (System)
        | APFS Volume Disk (Role): disk4s5 (Data)
          APFS Volume Disk (Role): disk6s1 (Backup)
        """
        let roles = APFSRolePolicy.parse(report)
        XCTAssertEqual(roles?.count, 4)
        XCTAssertEqual(roles?["disk6s1"], .backup)
        XCTAssertTrue(roles?["disk6s1"]?.isTimeMachineRelated == true)
        XCTAssertTrue(APFSRolePolicy.isTimeMachine(mountListed: false, bsdName: "disk6s1", roles: roles ?? [:]))
        XCTAssertTrue(APFSRolePolicy.isTimeMachine(mountListed: true, bsdName: nil, roles: [:]))
        XCTAssertFalse(APFSRolePolicy.isTimeMachine(mountListed: false, bsdName: "disk4s5", roles: roles ?? [:]))
        XCTAssertFalse(roles?["disk4s1"]?.isTimeMachineRelated == true)
        XCTAssertFalse(roles?["disk4s5"]?.isTimeMachineRelated == true)
        XCTAssertEqual(APFSRolePolicy.parse("APFS Volume Disk (Role): disk8s1 (Sidecar)")?["disk8s1"], .sidecar)
        XCTAssertNil(APFSRolePolicy.parse("APFS Volume Disk (Role): disk6s1 (Backup)\nAPFS Volume Disk (Role): disk6s1 (Backup)"))
        XCTAssertNil(APFSRolePolicy.parse("APFS Volume Disk (Role): disk6s1 Backup"))
    }

    func testUnmountAuthorizationFailClosed() {
        func permitted(_ lab: Bool = false, _ ejectable: Bool = true,
                       _ protected: Bool = false, _ whole: Bool = false,
                       _ identity: Bool = true, _ complete: Bool = true,
                       _ certified: Bool = true) -> Bool {
            UnmountAuthorizationPolicy.permitsUnmount(
                isLab: lab, isEjectable: ejectable, isProtected: protected,
                wholeDisk: whole, identityVerified: identity,
                fullPhysicalInventoryVerified: complete, certified: certified)
        }
        XCTAssertFalse(UnmountAuthorizationPolicy.runtimeCertified)
        XCTAssertFalse(UnmountAuthorizationPolicy.permitsUnmount(
            isLab: false, isEjectable: true, isProtected: false,
            wholeDisk: false, identityVerified: true, fullPhysicalInventoryVerified: true))
        XCTAssertFalse(permitted(true))
        XCTAssertFalse(permitted(false, false))
        XCTAssertFalse(permitted(false, true, true))
        XCTAssertFalse(permitted(false, true, false, false, false))
        XCTAssertFalse(permitted(false, true, false, true, true, false))
        XCTAssertTrue(permitted())
        XCTAssertTrue(permitted(false, true, false, true, true, true))
    }

    func testResourceMonitorParsesLocalizedPS() {
        let sample = ProcessResourceSample.parse(" 0,0 48592 00:03\n")
        XCTAssertEqual(sample?.cpuPercent, 0)
        XCTAssertEqual(sample?.rssKiB, 48592)
        XCTAssertEqual(sample?.elapsed, "00:03")
        XCTAssertEqual(sample?.rssMiB ?? 0, 48592.0 / 1024.0, accuracy: 0.00001)
        XCTAssertEqual(ProcessResourceSample.parse("125.3 49184 01:03:07")?.cpuPercent, 125.3)
        XCTAssertEqual(ProcessResourceSample.parse("0 46000 5-02:03:04")?.elapsed, "5-02:03:04")
        XCTAssertNil(ProcessResourceSample.parse("nan 100 00:01"))
        XCTAssertNil(ProcessResourceSample.parse("-0.1 100 00:01"))
        XCTAssertNil(ProcessResourceSample.parse("0.1 -100 00:01"))
        XCTAssertNil(ProcessResourceSample.parse("0.1 100 wrong"))
    }

    func testResourceFooterSeverityPolicy() {
        let idle = ProcessResourceSample.parse("0.0 72500 00:23")!
        let warning = ProcessResourceSample.parse("60 72500 00:24")!
        let critical = ProcessResourceSample.parse("125 72500 00:25")!
        var policy = ResourceHealthPolicy()

        XCTAssertEqual(policy.evaluate(idle), ResourceHealth(cpu: .normal, memory: .normal))
        XCTAssertEqual(policy.evaluate(warning).cpu, .normal)
        XCTAssertEqual(policy.evaluate(warning).cpu, .normal)
        XCTAssertEqual(policy.evaluate(warning).cpu, .warning)
        policy.reset()
        XCTAssertEqual(policy.evaluate(critical).cpu, .normal)
        XCTAssertEqual(policy.evaluate(critical).cpu, .normal)
        XCTAssertEqual(policy.evaluate(critical).cpu, .critical)
        XCTAssertEqual(policy.evaluate(idle).cpu, .normal)
        XCTAssertEqual(policy.evaluate(ProcessResourceSample.parse("0 262144 00:23")!).memory, .warning)
        XCTAssertEqual(policy.evaluate(ProcessResourceSample.parse("0 524288 00:23")!).memory, .critical)
        XCTAssertEqual(policy.evaluate(ProcessResourceSample.parse("0 262143 00:23")!).memory, .normal)
        XCTAssertEqual(ResourceSeverity.warning.symbol, "!")
        XCTAssertEqual(ResourceSeverity.critical.symbol, "!!")
    }

    func testAPFSPhysicalTopologyVerification() {
        let report = """
        | APFS Container Reference: disk4
        | APFS Physical Store Disk: disk0s2
        | APFS Volume Disk (Role): disk4s1 (System)
        | APFS Container Reference: disk6
        | APFS Physical Store Disk: disk5s2
        | APFS Volume Disk (Role): disk6s1 (Backup)
        """
        let groups = APFSContainerTopologyPolicy.parse(report)
        XCTAssertEqual(groups?.count, 2)
        XCTAssertEqual(groups?.last?.volumeRoles["disk6s1"], .backup)
        let plist: [String: Any] = ["AllDisksAndPartitions": [
            ["DeviceIdentifier": "disk0", "Partitions": [["DeviceIdentifier": "disk0s2"]]],
            ["DeviceIdentifier": "disk4", "APFSVolumes": [["DeviceIdentifier": "disk4s1"]]],
            ["DeviceIdentifier": "disk5", "Partitions": [["DeviceIdentifier": "disk5s2"]]],
            ["DeviceIdentifier": "disk6", "APFSVolumes": [["DeviceIdentifier": "disk6s1"]]]
        ]]
        let inventory = DiskPartitionInventoryPolicy.parse(plist)!
        let storeInfo = [
            "disk0s2": "Device Identifier: disk0s2\nPart of Whole: disk0",
            "disk5s2": "Device Identifier: disk5s2\nPart of Whole: disk5"
        ]
        let links = APFSContainerTopologyPolicy.resolve(groups ?? [], inventory: inventory,
                                                         diskutilInfoByStore: storeInfo)
        XCTAssertEqual(links?.count, 2)
        XCTAssertEqual(links?.last?.wholeDiskIDs, Set(["disk5"]))
        XCTAssertEqual(links?.last?.hasProtectedRole, true)
        XCTAssertNil(APFSContainerTopologyPolicy.resolve(groups ?? [], inventory: inventory,
                     diskutilInfoByStore: ["disk0s2": storeInfo["disk0s2"]!]))
        XCTAssertNil(APFSContainerTopologyPolicy.parse(
            "APFS Container Reference: disk6\nAPFS Volume Disk (Role): disk6s1 (Backup)"))
    }

    func testProtectedSiblingAPFSPhysicalSummary() {
        let data = APFSPhysicalLink(
            containerID: "disk3", physicalStoreIDs: ["disk0s3"],
            wholeDiskIDs: ["disk0"], volumeRoles: ["disk3s1": .noSpecificRole])
        let system = APFSPhysicalLink(
            containerID: "disk4", physicalStoreIDs: ["disk0s2"],
            wholeDiskIDs: ["disk0"], volumeRoles: ["disk4s1": .system])
        let backup = APFSPhysicalLink(
            containerID: "disk6", physicalStoreIDs: ["disk5s2"],
            wholeDiskIDs: ["disk5"], volumeRoles: ["disk6s1": .backup])
        XCTAssertFalse(data.hasProtectedRole)
        XCTAssertEqual(APFSContainerTopologyPolicy.protectedWholeDiskIDs(in: [data, system]), Set(["disk0"]))
        XCTAssertEqual(APFSContainerTopologyPolicy.protectedWholeDiskIDs(in: [data, system, backup]),
                       Set(["disk0", "disk5"]))
        XCTAssertTrue(APFSContainerTopologyPolicy.containsBackupRole(in: [backup]))
        XCTAssertFalse(APFSContainerTopologyPolicy.containsBackupRole(in: [data, system]))
    }
}
