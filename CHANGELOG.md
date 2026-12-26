# Changelog

Every version has its own number and release date, newest first. When the day is not documented, only the month is given. The [versioning rule](CONTRIBUTING.md#versions) explains how numbers are chosen.

The same versions, in English and Italian, are in DiscoBar itself: **Settings > DiscoBar v… >** click the version. That history lists what users can see; this file adds the technical details.

No version has been published as a downloadable app.

> The commits of 1.1.2 and 1.2.0 still say 1.1.1 in `Info.plist`, so apps built from them show 1.1.1. The numbers were assigned later, and the Git history has not been rewritten.

## 1.2.2 – 2026-12-26

An optional "Buy me a beer" link in the About window.

### Added
- "Buy me a beer" below the signature in the About window. A click opens `https://buymeacoffee.com/thedomix72` in the default browser. It is optional and unlocks nothing.
- In the About window, Tab moves between the version and the beer link, and the space bar opens the selected one.

### Technical
- The address is written once, in `AboutWindow.swift`, without parameters. DiscoBar still makes no network requests and does not count clicks.
- VoiceOver gets the line as a link. Tab reaches both lines even when keyboard navigation is off in macOS.
- `test_static.sh` allows one web address in the app, opened only from a click. It rejects network APIs, unexpected frameworks and commands, and invitations anywhere else in the app.
- `CFBundleVersion` is 7.

## 1.2.1 – 2026-12-26

Notifications, launch at login and version history.

### Added
- Notifications and launch at login in every build. Both are off until you turn them on.
- Notifications cover low disk space and completed ejections. macOS asks for permission on the first click. If it is denied, the item says so and opens System Settings.
- Turning on notifications also warns about disks that are already low on space.
- Launch at Login works only from `/Applications`. Elsewhere the item is grey and says why.
- The check marks show the real macOS state, including "approval required" for launch at login. If macOS refuses the change, a window shows its error.
- If DiscoBar is already in Login Items, for example added by hand, the item says so and does not add it twice.
- A second copy opened from another folder says that DiscoBar is already open, then closes.
- A version history window with every change in every version, in English and Italian. It works offline, scrolls from the keyboard and closes with Esc.
- The day of release in the About window. Clicking the version opens the version history.

### Changed
- The version item in Settings is shorter: "DiscoBar v1.2.1".

### Technical
- `AppMode` and the `DISCOBAR_PRODUCTION` switch are gone: the default and release builds run the same code.
- The saved notification preference is now off by default. The permission is read from macOS every time the menu opens.
- `SingleInstance` compares kernel start times, so exactly one copy stays open.
- `Info.plist` is the only source of the current version and date. `DiscoBarReleaseDate` changed from `MM.YYYY` to `YYYY-MM-DD`. `CFBundleVersion` is 6: it goes up by one with every version.
- `test_static.sh` checks that versions and dates match in `Info.plist`, this file and the version history, and that every entry exists in both languages.

## 1.2.0 – 2026-12-26

Ejection is back, with new checks. Commit `8a43340`, pull request #11.

### Safety
- Ejection is back, in every build, with new checks described in [SAFETY.md](docs/SAFETY.md). So far it has been tried on APFS, HFS+ and exFAT disk images and on an ext4 SD card. USB disks, real Time Machine disks and network volumes are still to be tried.
- The whole physical disk is checked right before ejecting, unmounted volumes included. One Time Machine volume protects the entire disk.
- The startup disk and internal disks are never ejected.
- A disk that changed since you chose it, or that shares its identifier with a clone, is not ejected.
- Ejection is never forced, and every refusal has an explanation.
- An HFS+ disk without a backup folder is no longer reported as unknown. Neither is a mounted volume with a format that Time Machine cannot use, such as ext4 or NTFS through a third-party driver.
- An unmounted network Time Machine destination is recognized by its share name.
- `tmutil` and `diskutil` are stopped if they take too long. In that case nothing is ejected.

### Added
- ⏏ ejects the whole disk; ⌥-click unmounts only that volume.
- A confirmation that lists the other volumes on the same disk, and the disks in Eject All. Unmounted service partitions are checked but not listed.
- Eject All ejects one disk at a time, starting with disk images. Network volumes are not included.
- When a disk is in use, the message names the app that uses it. If macOS does not say which one, it suggests closing open files.
- If some volumes are still mounted, a message lists them and says not to disconnect the disk.
- Progress and result of an ejection in the menu bar.

### Changed
- A failed ejection opens a window with the reason instead of sending a notification.
- The tooltip of a Time Machine disk says that DiscoBar does not eject it.
- The "read-only" label at the top of the menu is gone.

### Fixed
- Two cloned disks have separate rows: a click no longer acts on the other one.
- Messages from macOS, such as the one for a disk in use, are in the same language as DiscoBar.

### Technical
- Permission is an `EjectionPlan` that only `EjectionPolicy` can create. It is verified again after the confirmation.
- `diskutil`, `tmutil` and the I/O Registry must agree on the disk. Only `Ejector+System.swift` unmounts.
- `Info.plist` declares English and Italian, so macOS uses the same language as DiscoBar.
- Notifications and launch at login were still unavailable in the default build.

## 1.1.2 – 2026-12-26

The DiscoBar name and clearer rows. Commits `3cc79ff` to `fb9aa94`, the first public ones, including pull request #10. Still read-only.

### Safety
- Time Machine status can be protected, not protected or unknown. Unknown blocks ejection like protected.
- An unrecognized APFS role affects only its own volume.

### Changed
- The app is called DiscoBar again, no longer DiscoBar LAB. The menu bar shows only the icon and the free space.
- Read-only default build, separate from the release build: its own folder, identifier and settings. Settings saved by DiscoBar LAB are not carried over.

### Fixed
- A long disk name ends with "…" and no longer hides the Time Machine and read-only labels.
- Free space is aligned to the right.
- The default build shows notifications and launch at login as unavailable.
- Menu bar tooltips follow the system language.

### Technical
- The startup volume is an APFS snapshot: it now takes the role of its own volume.
- The release build is requested with `DISCOBAR_RELEASE=1` and goes to `build/release`.
- Menu screenshots in the READMEs.

## 1.1.1 – 2026-11

Private read-only version, called DiscoBar LAB. Its commits are not in this repository.

### Safety
- Ejection is disabled in every build until the requirements in [SAFETY.md](docs/SAFETY.md) are met.
- Time Machine volumes are also recognized by their APFS role, not only through `tmutil`.
- `tmutil` and `diskutil` are stopped if they take longer than 4 seconds.

### Added
- LAB build: read-only, separate from production, and the default.
- DiscoBar's own CPU, memory and uptime at the bottom of the menu.
- Read-only scripts to inspect disks, partitions and APFS containers.
- Privacy manifest, plus a signing and notarization script that has not been tested yet.
- Automated checks for the decision logic.

### Changed
- Quit is always the last item in the menu.
- Fewer menu updates when nothing has changed.
- Changing the units or the threshold updates the rows right away.
- Connecting or disconnecting several disks together causes one update.

### Fixed
- Free space and percentage are kept within possible values.
- Network volumes use a system symbol, so an unreachable one does not slow down the menu.

### Technical
- A bundle identifier of its own, different from 1.1.0, so the two apps never share settings.

## 1.1.0 – 2026-10

Private build.

- About window with icon, version and release month.
- It opens from the version item in Settings and closes with the red button, Close or Esc.

### Technical
- The release month is stored in `Info.plist` as `DiscoBarReleaseDate`.

## 1.0.0 – 2026-10-26

Private build, first numbered version.

- Volumes grouped by type, with free space and percentage.
- Choice of the disk shown in the menu bar.
- A click on a row opens the volume in Finder.
- Disk ejection, one at a time or all together. ⌥-click unmounts one volume. A notification reports the result.
- Low-space warnings with a threshold.
- Time Machine label.
- Units, notifications and launch at login in the settings.
- App icon, and version number in the menu.
- English and Italian.

### Technical
- Volumes are read in parallel, with a time limit and one pending read each, so a slow network share does not freeze the menu.
- An open menu is updated in place, never rebuilt.
- The list updates on mount, unmount, rename and wake events, plus a 30-second timer.
