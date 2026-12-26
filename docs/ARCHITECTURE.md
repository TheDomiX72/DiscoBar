# Architecture

DiscoBar is a single AppKit process with no Dock icon and no dependencies outside Apple's frameworks. Code comments are in Italian, with a few in English.

## Flow

1. `MenuController` listens for mount, unmount, rename and wake events, and runs a 30-second timer.
2. On an event, `VolumeScanner` reads the Time Machine destinations and the APFS roles again. The timer only refreshes the volumes.
3. `VolumeScanner` reads all volumes in parallel. It waits 3 seconds at most, so a stalled network share cannot freeze the menu; slow volumes keep their last known values.
4. The policies turn what was read into decisions. They are pure functions: they receive the readings and never touch the interface.
5. `MenuController` updates the menu bar and the menu. An open menu is updated in place, never rebuilt, so rows do not move under the pointer.
6. A click on ⏏ starts a separate path. `Ejector` takes a `DiskSnapshot`, `EjectionPolicy` returns a plan or a refusal, `MenuController` asks for confirmation if needed, and `Ejector` checks everything again before the only unmount call. [SAFETY.md](SAFETY.md) explains the rules.

## Files

| File in `Sources/DiscoBar` | Role |
|---|---|
| `main.swift`, `AppDelegate.swift` | Start-up |
| `MenuController.swift` | Menu bar, menu, settings, ejection questions and messages |
| `VolumeRowView.swift` | One disk row |
| `VolumeScanner.swift` | Reads volumes, Time Machine destinations and APFS roles |
| `LowSpaceMonitor.swift` | Low-space warnings and notifications |
| `ResourceFooter.swift`, `ProcessResourceSample.swift`, `ResourceHealthPolicy.swift` | DiscoBar's own CPU, memory and uptime, sampled only while the menu is open |
| `AboutWindow.swift` | About window |
| `Support.swift` | Build mode, settings, formatting, English and Italian text |
| `DiskSpacePolicy.swift` | Free space, threshold and warning logic |
| `APFSRolePolicy.swift` | APFS roles and Time Machine status |
| `SystemReport.swift` | The three read-only commands DiscoBar runs |
| `DiskSnapshot.swift`, `DiskProbe+System.swift` | One reading of all disks, and the real sources behind it. Tests replace them with invented ones |
| `EjectionPolicy.swift`, `EjectionMessages.swift` | The decision to eject or refuse, and the text of refusals, confirmations and errors |
| `Ejector.swift`, `Ejector+System.swift` | Runs one ejection at a time; the second file holds the only unmount call |
| `EjectionSafetyPolicy.swift` | Candidates for Eject All, and distinct rows for cloned disks |
| `UnmountAuthorizationPolicy.swift`, `PhysicalEjectionPolicy.swift` | Final rules that must allow an ejection |
| `APFSPhysicalStorePolicy.swift`, `PhysicalStoreParentPolicy.swift`, `DiskPartitionInventoryPolicy.swift`, `APFSContainerTopologyPolicy.swift` | Physical disk mapping. `PhysicalStoreParentPolicy` is used only by the diagnostics and the tests |

## Default and release builds

Both builds are called DiscoBar. The mode is chosen at compile time, so editing the finished app cannot change it. In the code, `AppMode.isLab` is true in the default build, where notifications and launch at login are unavailable. Ejection works the same way in both.

| | Default | Release |
|---|---|---|
| App | `build/DiscoBar.app` | `build/release/DiscoBar.app` |
| Bundle identifier | `io.github.thedomix72.discobar.readonly` | `io.github.thedomix72.discobar` |

The separate identifiers keep the settings of the two builds apart. The default one still ends in `readonly`, from when that build could not eject: changing it would lose the saved settings.

## Tests

| What | How |
|---|---|
| `Tests/smoke` | 339 checks on the policies, on the whole ejection path with an invented Mac and on the language of macOS messages, run by `scripts/test_static.sh` |
| `scripts/test_static.sh` | Also checks script syntax and searches the source for the safety barriers |
| `Tests/DiscoBarTests` | 15 XCTest tests, never run so far: they need the full Xcode |

The menu and the scanner have no automated tests that run them.
