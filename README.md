<p align="center"><img src="docs/icon-1024.png" width="128" alt="DiscoBar icon"></p>

# DiscoBar

See the free space of every disk connected to your Mac, right from the menu bar.

English · [Italiano](README.it.md)

> **Ejection is cautious by design.** DiscoBar checks what is on the physical disk right before acting, never forces, and never ejects a disk that also holds a Time Machine backup. When it cannot check, it refuses and says why. [How it decides](docs/SAFETY.md).
>
> So far it has been tried on APFS, HFS+ and exFAT disk images and on an ext4 SD card. USB disks, real Time Machine disks and network volumes are still to be tried.

<p align="center"><img src="docs/menu-en.png" width="408" alt="DiscoBar menu with five sample disks, grouped as local, external and network. Backup is labelled Time Machine, Travel is shown in red with 4% free. External and network disks have an eject button, except Backup."></p>
<p align="center"><em>DiscoBar with sample disks: names and sizes are invented.</em></p>

## Status

DiscoBar is a work in progress. There is no app to download yet: you build it from source.

## What it does

- Lists mounted volumes by type: local, external, network, disk images and optical.
- Shows free space and percentage, counting purgeable space as Finder does.
- Keeps one volume of your choice visible in the menu bar.
- Turns the value red when free space drops below a threshold: 5, 10, 15 or 20%.
- Labels Time Machine volumes, and says so when it could not verify one.
- Ejects external disks, disk images, optical discs and network volumes, one at a time or all together.
- Shows its own CPU, memory and uptime at the bottom of the menu.
- Speaks English and Italian, following the system language.

It is written in Swift and AppKit with no third-party dependencies. It updates when a volume is mounted, unmounted or renamed, and when the Mac wakes. A 30-second timer refreshes free space.

## Build and run

You need macOS 13 or later and Apple's Command Line Tools with Swift 5.9 or later. From the project folder:

```bash
./scripts/test_static.sh
./scripts/build_app.sh
open build/DiscoBar.app
```

DiscoBar runs from the `build` folder. Only **Launch at Login** needs it to be in `/Applications`. To close it, choose **Quit** from its menu.

| | Default | Release (`DISCOBAR_RELEASE=1`) |
|---|---|---|
| Ejection, notifications, launch at login | Available | Available |
| Signature | Ad hoc, for your own Mac | Needs a Developer ID certificate |
| App | `build/DiscoBar.app` | `build/release/DiscoBar.app` |

The two builds do not share settings.

## How to use it

| Action | Result |
|---|---|
| Click the menu bar icon | Opens the list of volumes |
| Click a disk's icon in its row | Shows that disk in the menu bar |
| Click the rest of the row | Opens the volume in Finder |
| Click ⏏ | Ejects the whole disk. If it holds other volumes, DiscoBar lists them and asks first |
| ⌥-click ⏏ | Unmounts that volume only; the disk stays connected |
| **Eject All External Disks** | Lists the disks and asks, then ejects them one at a time. Network volumes are not included |
| Hover over a row | Shows free and total space, the percentage used and any Time Machine status |
| **Settings** | Units, low-space threshold, notifications, launch at login, version |
| **Settings > DiscoBar v…** | Opens the About window. Click the version there to see every change in every version. **Buy me a beer** opens a web page in your browser |

**Notifications** and **Launch at Login** are off until you turn them on in **Settings**:

- **Notifications** warn you when a disk is running out of space and when an ejection is complete. macOS asks for permission on the first click. If you refuse, the item says so and opens System Settings.
- **Launch at Login** shows the state reported by macOS, including "approval required". If you already added DiscoBar to Login Items by hand, it says so instead of adding it twice.

Only one copy of DiscoBar stays open. If you open a second one from another folder, it tells you and closes.

## Known limitations

- **Ejection has not been tried on physical USB disks, real Time Machine disks or network volumes yet.** It has been tried on APFS, HFS+ and exFAT disk images, and on an SD card formatted as ext4 with a third-party driver.
- **Some disks are refused on purpose**: RAID, Fusion and Xsan volumes, and disks with an unmounted partition that is HFS+ or of an unknown type. Use Finder for those.
- **Notifications and Launch at Login have only been partly tried on a real Mac**, with 1.2.1 and then 1.2.2 installed in `/Applications`.
  - Tried: turning on both items from the menu, including the macOS permission for notifications; the About window and the version history; a second copy opened from another folder, which says DiscoBar is already open and closes; updating the app from 1.2.1 to 1.2.2, after which both items were still on.
  - Not tried yet: a notification arriving after an ejection or for low disk space; DiscoBar opening after you log out and back in.
- **macOS may treat every new build as a different app**, because an ad hoc signature changes with the code. Both items stayed on in the one update tried, but this is not guaranteed: after an update, check both items in **Settings**. Only a Developer ID signature gives the app a stable identity.
- **The release build has never been tested**, only type-checked.
- **The 15 XCTest tests have never been run.** They need the full Xcode. The checks in `test_static.sh` do run, but they cover the decision logic, not the menu or the disk scanner.
- **Tested on one Mac only**, with Apple Silicon. Intel Macs and other macOS versions are untested.
- **No signed or notarized app is available.**
- **Time Machine detection has been checked on real APFS, optical and ext4 volumes, and on APFS, HFS+ and exFAT disk images.** Physical HFS+ and exFAT disks, real Time Machine disks, other formats and network volumes are covered by automated checks only.
- **Cloned disks cannot be ejected while both are connected.** Two volumes with the same UUID are listed separately, but DiscoBar refuses to eject either.
- **Accessibility is unverified.** Disk rows respond to the mouse; VoiceOver and keyboard use have not been checked.
- **Long runs are unmeasured.** Memory settled at about 76 MiB in a 15-minute test.
- **Binary units are still labelled "GB"**, not "GiB".

## Contributing

Issues and pull requests are welcome in English or Italian. Start with [CONTRIBUTING.md](CONTRIBUTING.md). Changes to ejection follow the [safety rules](docs/SAFETY.md).

- [Architecture](docs/ARCHITECTURE.md)
- [Safety](docs/SAFETY.md)
- [Security policy](SECURITY.md)
- [Support](SUPPORT.md)
- [Code of conduct](CODE_OF_CONDUCT.md)
- [Changelog](CHANGELOG.md)

## Support the project

DiscoBar is free and open source. If you find it useful, or reuse it in your own project, you can [buy me a beer](https://buymeacoffee.com/thedomix72) 🍺. It is optional and does not buy support, features or priority. The same link is in the About window. DiscoBar opens it only when you click it, and never connects to the Internet by itself.

## Origin and inspiration

DiscoBar is an independent macOS menu bar app inspired by [FreeSpace](https://apps.apple.com/us/app/freespace/id457520846?mt=12) by Luma Fung (Lumus Work). Both apps share the general idea of showing the free space of local, external and network volumes from the menu bar.

DiscoBar has its own Swift implementation based on Apple's public frameworks, with a focus on Apple Silicon, APFS topology and safe disk operations. It contains no code, text or artwork from FreeSpace. It is not a port, and it is not affiliated with or endorsed by its developer.

## License

[Apache License 2.0](LICENSE). Copyright 2026 TheDomiX. The license does not grant the right to use the DiscoBar name or icon as a trademark.
