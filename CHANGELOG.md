# Changelog

Version numbers follow `MAJOR.MINOR.PATCH`. No version has been published as a downloadable app.

## 1.1.1 – unreleased

### Safety
- Ejection is back, in every build, with new checks described in [SAFETY.md](docs/SAFETY.md). So far it has been tried on APFS, HFS+ and exFAT disk images and on an ext4 SD card. USB disks, real Time Machine disks and network volumes are still to be tried.
- The whole physical disk is checked right before ejecting, unmounted volumes included. One Time Machine volume protects the entire disk.
- A disk that changed since you chose it, or that shares its identifier with a clone, is not ejected.
- Ejection is never forced, and every refusal has an explanation.
- Time Machine status can be protected, not protected or unknown. Unknown blocks ejection like protected.
- An HFS+ disk without a backup folder is no longer reported as unknown. Neither is a mounted volume with a format that Time Machine cannot use, such as ext4 or NTFS through a third-party driver.
- An unmounted network Time Machine destination is recognized by its share name.
- An unrecognized APFS role affects only its own volume.
- Time Machine volumes are also recognized by their APFS role, not only through `tmutil`.
- `tmutil` and `diskutil` are stopped if they take too long. In that case nothing is ejected.

### Added
- Default build separate from the release build: its own folder, identifier and settings.
- A confirmation that lists the other volumes on the same disk, and the disks in Eject All. Unmounted service partitions are checked but not listed.
- When a disk is in use, the message names the app that uses it. If macOS does not say which one, it suggests closing open files.
- Progress and result of an ejection in the menu bar.
- Notifications and launch at login in the default build too. Both are off until you turn them on, and their check marks show the real macOS state.
- A second copy opened from another folder says that DiscoBar is already open, then closes.
- DiscoBar's own CPU, memory and uptime at the bottom of the menu.
- Read-only scripts to inspect disks, partitions and APFS containers.
- Privacy manifest, plus a signing and notarization script that has not been tested yet.
- Automated checks for the decision logic.

### Changed
- Quit is always the last item in the menu.
- Fewer menu updates when nothing has changed.

### Fixed
- A long disk name ends with "…" and no longer hides the Time Machine and read-only labels.
- Free space is aligned to the right.
- Two cloned disks have separate rows: a click no longer acts on the other one.
- Menu bar tooltips follow the system language.
- Messages from macOS, such as the one for a disk in use, are in the same language as DiscoBar.

## 1.1.0 – October 2026

Private build.

- About window with icon, version and release month.

## 1.0.0 – October 2026

Private build, first numbered version.

- Volumes grouped by type, with free space and percentage.
- Choice of the disk shown in the menu bar.
- Disk ejection, one at a time or all together.
- Low-space warnings with a threshold.
- Time Machine label.
- Units, notifications and launch at login in the settings.
