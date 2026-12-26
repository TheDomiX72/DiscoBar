# Changelog

Version numbers follow `MAJOR.MINOR.PATCH`. No version has been published as a downloadable app.

## 1.1.1 – unreleased

### Safety
- Ejection is disabled in every build until the requirements in [SAFETY.md](docs/SAFETY.md) are met.
- Time Machine status can be protected, not protected or unknown. Unknown blocks ejection like protected.
- An unrecognized APFS role affects only its own volume.
- Time Machine volumes are also recognized by their APFS role, not only through `tmutil`.
- `tmutil` and `diskutil` are stopped if they take longer than 4 seconds.

### Added
- Read-only default build, separate from the release build: its own folder, identifier and settings.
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
- The default build shows notifications and launch at login as unavailable.
- Menu bar tooltips follow the system language.

## 1.1.0 – October 2026

Private build.

- About window with icon, version and release month.

## 1.0.0 – October 2026

Private build, first numbered version.

- Volumes grouped by type, with free space and percentage.
- Choice of the disk shown in the menu bar.
- Disk ejection, one at a time or all together. Disabled since 1.1.1.
- Low-space warnings with a threshold.
- Time Machine label.
- Units, notifications and launch at login in the settings.
