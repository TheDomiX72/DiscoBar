# Safety: why ejection is disabled

DiscoBar cannot eject or unmount a disk. This is deliberate, and it applies to every build, including release.

This page explains what could go wrong, what blocks it today, and what has to be true before that can change.

## What could go wrong

Ejecting a disk affects the whole physical device, not just the volume you click. Unmounted and hidden partitions are affected too.

Take an external drive with two volumes: one for photos, one used by Time Machine. The photo volume looks like an ordinary external disk. Ejecting it would also disconnect the backup, possibly while it is being written.

macOS makes this easy to miss:

- An APFS container appears as a disk of its own. Its number says nothing about the physical disk underneath.
- One physical disk can hold several containers, and each container several volumes.
- The volumes shown in Finder are only the mounted ones.
- Disk numbers such as `disk4` can change after a restart or a reconnection. They never identify a disk permanently.

So the rule is: **when DiscoBar does not know, it must refuse.**

## What blocks ejection today

| Barrier | Where |
|---|---|
| The build is read-only unless a release is requested at compile time | `Support.swift` |
| `runtimeCertified` is `false` | `UnmountAuthorizationPolicy.swift` |
| `identityVerified` and `fullPhysicalInventoryVerified` are passed as `false` | `MenuController.swift` |
| Eject buttons are hidden and the bulk command is disabled | `VolumeRowView.swift`, `MenuController.swift` |
| One function performs every unmount, after all the checks | `unmount` in `MenuController.swift` |

`scripts/test_static.sh` fails if any of the three certification values changes. None of the scripts unmounts or ejects a disk, or needs administrator rights.

## Time Machine status

Every volume is **protected**, **not protected** or **unknown**. Unknown blocks ejection exactly like protected.

DiscoBar combines two sources: the destinations reported by `tmutil` and the APFS roles reported by `diskutil`. A volume is protected if `tmutil` lists it as a destination, or if it has an APFS backup role. Otherwise:

| Volume | Status when `tmutil` can be read |
|---|---|
| APFS with a recognized, non-backup role or no specific role | Not protected |
| APFS with an unrecognized role, or missing from the report | Unknown |
| Any APFS volume, if the whole report is unreadable | Unknown |
| HFS+, including inside a disk image | Unknown: it may hold a backup and has no role to read |
| exFAT, FAT, NTFS, optical | Not protected |
| Network | Not protected (see S7) |
| Unrecognized file system | Unknown |

If `tmutil` cannot be read, every volume without a backup role is unknown.

"Not protected" only means that no Time Machine backup was found on that volume. It is not permission to eject.

## What is needed to enable ejection

All of these are required. None can be traded for another.

| ID | Requirement | State |
|---|---|---|
| S1 | A failed Time Machine check must not make a disk look unprotected | Done |
| S2 | Protection must cover the whole physical disk: one protected volume protects all the others on it | Missing. The logic exists for diagnostics but is not connected to the app |
| S3 | The disk's identity must be checked again immediately before the operation. Today the path comes from an earlier scan, and another disk may have taken its place | Missing |
| S4 | Two cloned disks must be told apart. Today a volume is identified by its UUID, which a block-level clone shares, and actions use the first match | Missing |
| S5 | Certification must not be a plain true or false value. It should be an object that only a verified inventory can create | Missing |
| S6 | The inventory must be complete: every physical disk, container and partition, mounted or not. Anything unclassified must block the operation | Partial, diagnostics only |
| S7 | If a network Time Machine destination exists without a mount point, network volumes must be unknown | Missing |
| S8 | Failure cases must be tested along the whole path: missing disk, topology that changes midway, timeouts, unreadable output | Partial |

S6 has a further weakness. The APFS topology is read from the text output of `diskutil apfs list`, which may change between macOS versions. Structured output would be safer.

### Testing on real disks

- Use **only disposable media**: disks whose entire content you can afford to lose.
- Never test on an internal disk, a Time Machine disk or a disk holding your only copy of something.
- Test on real disks only after S1 to S8 are met and the automated tests pass.
- Do not enable ejection in your own copy to try it out on disks that matter.

### Changing the certification values

`runtimeCertified`, `identityVerified` and `fullPhysicalInventoryVerified` are not changed in an ordinary pull request. That takes a dedicated proposal, evidence for every requirement above and the maintainer's explicit approval.

## Read-only diagnostics

These scripts only read information. They help when working on S2 and S6:

```bash
bash scripts/inspect_apfs_topology.sh
bash scripts/inspect_partition_inventory.sh
bash scripts/inspect_apfs_roles.sh
```

Their output contains disk identifiers and roles, not volume names. `diagnose_disk_topology.sh` gives more detail, names included: **check its output before sharing it.**
