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
| `LowSpaceMonitor.swift` | Decides when to warn about low space |
| `NotificationState.swift`, `Notifier.swift` | What the Notifications item shows, and the real permission and delivery behind it |
| `LoginItemState.swift`, `LoginItem+System.swift` | What the Launch at Login item shows, and the real macOS login item behind it |
| `SingleInstance.swift` | Keeps one copy open when two are started from different folders |
| `ResourceFooter.swift`, `ProcessResourceSample.swift`, `ResourceHealthPolicy.swift` | DiscoBar's own CPU, memory and uptime, sampled only while the menu is open |
| `AboutWindow.swift`, `VersionHistoryWindow.swift`, `ClosablePanel.swift` | About window with the only web link, version history window, and the panel they share |
| `AppVersion.swift`, `VersionHistory.swift` | Current version and date, read from `Info.plist`; every version with its changes in Italian and English |
| `Support.swift` | Settings, formatting, English and Italian text |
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

Both builds are called DiscoBar and run the same code: `test_static.sh` rejects any conditional compilation. They differ only in signature, identifier and folder.

| | Default | Release |
|---|---|---|
| App | `build/DiscoBar.app` | `build/release/DiscoBar.app` |
| Bundle identifier | `io.github.thedomix72.discobar.readonly` | `io.github.thedomix72.discobar` |
| Signature | Ad hoc | Developer ID |

The separate identifiers keep the settings of the two builds apart. The default one still ends in `readonly`, from when that build could not eject: changing it would lose the saved settings.

## Versions

`Info.plist` is the only source of the current version, its date and its build number. `VersionHistory.swift` holds the text shown in the app, so it needs no network and no resource files. `test_static.sh` compares both with `CHANGELOG.md`. The numbering rule is in [CONTRIBUTING.md](../CONTRIBUTING.md#versions).

## Network

DiscoBar makes no network requests. The only web address in the app is the "Buy me a beer" link in `AboutWindow.swift`, which is handed to the default browser after a click. `test_static.sh` rejects any other address, network APIs, and frameworks or commands that are not on its list.

## Notifications and launch at login

- The check marks come from macOS, not from a saved preference. The notification permission is read again every time the menu opens, the login item every time the menu is built.
- macOS is asked for the notification permission only for people who turned notifications on. DiscoBar registers itself at login only after a click.
- `SMAppService` may not report an app that was added to Login Items by hand. DiscoBar also reads that list through a deprecated API, `LSSharedFileList`, because no current API does it without administrator rights. If it stops answering, only the "already in Login Items" hint is lost.
- An ad hoc signature identifies the app by a hash of its code, so macOS may treat every build as a new app. A Developer ID signature identifies the developer and survives updates.

## Tests

| What | How |
|---|---|
| `Tests/smoke` | 391 checks on the policies, on the whole ejection path with an invented Mac, on the states of the menu items, on versions and dates and on the language of macOS messages, run by `scripts/test_static.sh` |
| `scripts/test_static.sh` | Also checks script syntax and searches the source for the safety barriers |
| `Tests/DiscoBarTests` | 15 XCTest tests, never run so far: they need the full Xcode |

The menu and the scanner have no automated tests that run them.
