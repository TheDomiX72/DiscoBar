# Architecture

DiscoBar is a single AppKit process with no Dock icon and no dependencies outside Apple's frameworks. Code comments are in Italian, with a few in English.

## Flow

1. `MenuController` listens for mount, unmount, rename and wake events, and runs a 30-second timer.
2. On an event, `VolumeScanner` reads the Time Machine destinations and the APFS roles again. The timer only refreshes the volumes.
3. `VolumeScanner` reads all volumes in parallel. It waits 3 seconds at most, so a stalled network share cannot freeze the menu; slow volumes keep their last known values.
4. The policies turn what was read into decisions. They are pure functions, with no access to disks or to the interface.
5. `MenuController` updates the menu bar and the menu. An open menu is updated in place, never rebuilt, so rows do not move under the pointer.

## Files

| File in `Sources/DiscoBar` | Role |
|---|---|
| `main.swift`, `AppDelegate.swift` | Start-up |
| `MenuController.swift` | Menu bar, menu, settings and the only unmount function |
| `VolumeRowView.swift` | One disk row |
| `VolumeScanner.swift` | Reads volumes, Time Machine destinations and APFS roles |
| `LowSpaceMonitor.swift` | Low-space warnings and notifications |
| `ResourceFooter.swift`, `ProcessResourceSample.swift`, `ResourceHealthPolicy.swift` | DiscoBar's own CPU, memory and uptime, sampled only while the menu is open |
| `AboutWindow.swift` | About window |
| `Support.swift` | Build mode, settings, formatting, English and Italian text |
| `DiskSpacePolicy.swift` | Free space, threshold and warning logic |
| `APFSRolePolicy.swift` | APFS roles and Time Machine status |
| `EjectionSafetyPolicy.swift`, `UnmountAuthorizationPolicy.swift` | Rules that must allow an unmount; today they always refuse |
| `PhysicalEjectionPolicy.swift` | Whole-disk rule, used only by the tests |
| `APFSPhysicalStorePolicy.swift`, `PhysicalStoreParentPolicy.swift`, `DiskPartitionInventoryPolicy.swift`, `APFSContainerTopologyPolicy.swift` | Physical disk mapping, used only by the diagnostics and the tests |

The last two rows are the starting point for S2 and S6 in [SAFETY.md](SAFETY.md).

## Default and release builds

Both builds are called DiscoBar. The mode is chosen at compile time, so editing the finished app cannot change it. In the code, `AppMode.isLab` is true in the default, read-only build. Ejection is blocked in both.

| | Default | Release |
|---|---|---|
| App | `build/DiscoBar.app` | `build/release/DiscoBar.app` |
| Bundle identifier | `io.github.thedomix72.discobar.readonly` | `io.github.thedomix72.discobar` |

The separate identifiers keep the settings of the two builds apart.

## Tests

| What | How |
|---|---|
| `Tests/smoke/main.swift` | 176 checks on the policies, run by `scripts/test_static.sh` |
| `scripts/test_static.sh` | Also checks script syntax and searches the source for the safety barriers |
| `Tests/DiscoBarTests` | 15 XCTest tests, never run so far: they need the full Xcode |

The menu and the scanner have no automated tests that run them.
