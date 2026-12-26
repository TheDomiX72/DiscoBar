# Safety: how ejection works

DiscoBar can eject external disks, disk images, optical discs and network volumes. It uses the normal macOS ejection, never a forced one: if a disk is in use, macOS refuses, DiscoBar shows the error and does not try again.

This page explains what could go wrong, what DiscoBar checks before acting, and what it does not know.

## What could go wrong

Ejecting a disk affects the whole physical device, not just the volume you click. Unmounted and hidden partitions are affected too.

Take an external drive with two volumes: one for photos, one used by Time Machine. The photo volume looks like an ordinary external disk. Ejecting it would also disconnect the backup, possibly while it is being written.

macOS makes this easy to miss:

- An APFS container appears as a disk of its own. Its number says nothing about the physical disk underneath.
- One physical disk can hold several containers, and each container several volumes.
- The volumes shown in Finder are only the mounted ones.
- Disk numbers such as `disk4` can change after a restart or a reconnection. They never identify a disk permanently.

So the rule is: **when DiscoBar does not know, it refuses and says why.** What it does not know about one disk never blocks another.

## What is always blocked

- The startup disk, and every volume on the same physical disk.
- Internal disks. SD cards in a built-in reader and discs in a built-in drive are removable media, not internal disks.
- Time Machine volumes, and every physical disk that also holds one, mounted or not. ⌥-click is blocked too.
- Volumes that share their UUID with another connected volume.
- Volumes spread over several physical disks (RAID, Fusion Drive).

## What happens after a click

1. **Fresh readings.** DiscoBar reads `diskutil list`, `diskutil apfs list` and `tmutil destinationinfo`, the mounted volumes and the I/O Registry. Nothing comes from the menu except the identity of the volume you chose.
2. **Same volume?** Path, device and I/O Registry identifier must match what the menu showed. macOS gives a new identifier at every connection, so a different disk with the same name, number or UUID is noticed.
3. **Which physical disk?** The I/O Registry answers. `diskutil` must agree for every volume on that disk, and every mounted volume must be in the list.
4. **What does it hold?** Every partition and volume on that disk is checked for Time Machine, mounted or not.
5. **Confirmation**, if the disk holds other volumes. They are listed by name. Service partitions that are not mounted, such as EFI and Apple_Boot ("Boot OS X"), are checked like the others but not listed.
6. **Everything again.** Steps 1 to 4 are repeated after the confirmation. The result must be identical, and the identity is checked once more just before the request to macOS.
7. **After.** DiscoBar says that a disk was ejected only if none of its volumes is still mounted.

*Eject All External Disks* always asks first and lists the disks. It repeats all the steps for each disk, one at a time.

## Where the barriers are

| Barrier | Where |
|---|---|
| The decision, with a reason for every refusal | `EjectionPolicy.swift` |
| Permission is an `EjectionPlan`, an object that only `EjectionPolicy` can create | `EjectionPolicy.swift` |
| Two final rules, computed again from the readings | `UnmountAuthorizationPolicy.swift`, `PhysicalEjectionPolicy.swift` |
| Second verification right before acting | `Ejector.swift` |
| The only call that unmounts or ejects | `Ejector+System.swift` |

`scripts/test_static.sh` fails if another file unmounts a disk, if a force option appears, if a value that allows an ejection is fixed instead of computed, or if the second verification is removed. None of the scripts unmounts or ejects a disk, or needs administrator rights.

## Time Machine status

Every volume is **protected**, **not protected** or **unknown**. Unknown blocks ejection like protected, with an explanation.

A volume is protected if `tmutil` lists it as a destination, if it has an APFS backup role, or if it is an HFS+ volume with a `Backups.backupdb` folder. Otherwise:

| Volume | Status when `tmutil` can be read |
|---|---|
| APFS with a recognized, non-backup role or no specific role | Not protected |
| APFS with an unrecognized role, or missing from the report | Unknown |
| HFS+, mounted, without `Backups.backupdb` | Not protected |
| HFS+, not mounted or not readable | Unknown |
| Mounted, with any other format: exFAT, FAT, NTFS, ext4, optical, third-party drivers | Not protected: on local disks Time Machine only uses APFS, HFS+ and Xsan |
| Unmounted EFI, Windows and Linux partitions, tracks of a CD | Not protected: they cannot be a Time Machine destination |
| Network share with the same name as a Time Machine destination | Protected, on any server name |
| Other network shares | Not protected |
| Xsan, or a mounted volume whose format cannot be read | Unknown |
| Partition not mounted, of an unrecognized type | Unknown |

If `tmutil` cannot be read, nothing can be ejected.

For HFS+, DiscoBar only checks whether the folder exists. It does not open it.

### What it does not detect

- A shared folder on this Mac that receives the backups of *other* Macs. If a backup is running, macOS reports the disk as in use and nothing happens.
- Backups made by other apps.

## Requirements

These requirements were written when ejection was disabled. The last column says how each one is met now.

| ID | Requirement | State |
|---|---|---|
| S1 | A failed Time Machine check must not make a disk look unprotected | Done |
| S2 | One protected volume protects the whole physical disk | Done, including unmounted volumes |
| S3 | The disk's identity is checked again immediately before the operation | Done, twice, with the I/O Registry identifier |
| S4 | Two cloned disks must not be confused | Done: listed separately, and neither can be ejected |
| S5 | Permission is an object that only a verified inventory can create | Done: `EjectionPlan` |
| S6 | The inventory is complete, and anything unclassified blocks the operation | Done, for the chosen disk only. Another disk's problems do not matter |
| S7 | An unmounted network Time Machine destination must be protected | Done by share name, instead of blocking every network volume |
| S8 | Failure cases are tested along the whole path | Done with invented disks, and tried on real ones as described below. **USB disks, real Time Machine disks and network volumes are still to be tried** |

## Testing on real disks

| Tried | What |
|---|---|
| Disk images: APFS with two volumes, HFS+, exFAT, APFS with a Backup volume | Ejecting, ⌥-click, open file, disk replaced by a copy, two clones, Eject All. The disk with the Backup volume was refused |
| SD card, ext4 with a third-party driver | Ejecting, ⌥-click, open file, canceling and confirming Eject All |

Still to be tried: physical USB disks, real Time Machine disks and network volumes.

macOS decides when a disk is in use, not DiscoBar. On the SD card an open file stopped the ejection, but a shell whose current folder was on the card did not.

- Start with a disk image made for the test, then use a USB stick whose entire content you can afford to lose.
- Never test on an internal disk, a Time Machine disk or a disk holding your only copy of something.
- Run `./scripts/test_static.sh` first.

## Changing this code

A change to ejection needs its own pull request, automated tests for the failure cases and the maintainer's approval. It must not add a way to force an ejection, a second place that unmounts, or a fixed value where a check is needed.

## Read-only diagnostics

These scripts only read information. They help when DiscoBar refuses a disk and the reason is not clear:

```bash
bash scripts/inspect_apfs_topology.sh
bash scripts/inspect_partition_inventory.sh
bash scripts/inspect_apfs_roles.sh
```

Their output contains disk identifiers and roles, not volume names. `diagnose_disk_topology.sh` gives more detail, names included: **check its output before sharing it.**
