import Foundation
import ServiceManagement
import UserNotifications

// Solo le decisioni: qui non si registra nulla al login e non si chiede alcun permesso.
// LoginItem+System.swift e Notifier.swift restano fuori dalla compilazione dei test.

private func login(_ status: SMAppService.Status, _ path: String = "/Applications/DiscoBar.app", listed: Bool = false) -> LoginItemState {
    LoginItemState(bundlePath: path, status: status, isListed: listed)
}

private let allStatuses: [SMAppService.Status] = [.notRegistered, .enabled, .requiresApproval, .notFound]

private func testLoginItem() {
    check(login(.notRegistered) == .off && login(.notFound) == .off, "login never registered is off, not an error")
    check(!login(.notFound).isChecked && login(.notFound).click == .register, "login off: click registers")
    check(login(.enabled).isChecked && login(.enabled).click == .unregister, "login on: click unregisters")
    check(login(.enabled, listed: true) == .on, "login on: also in the list, still one item")

    let approval = login(.requiresApproval)
    check(!approval.isChecked && approval.click == .openSettings, "login approval required: no check mark, click opens System Settings")
    check(approval.title.contains(tr("approvazione richiesta", "approval required")) && approval.toolTip != nil, "login approval required: said in the title")
    check(login(.requiresApproval, listed: true) == .needsApproval, "login approval required wins over the list")

    for status in [SMAppService.Status.notRegistered, .notFound] {
        let listed = login(status, listed: true)
        check(listed == .alreadyListed && listed.isChecked && listed.click == .openSettings, "login added by hand: checked, never registered twice (\(status.rawValue))")
    }
    check(login(.notFound, listed: true).title != login(.notFound).title && login(.notFound, listed: true).toolTip != nil, "login added by hand: said in the title")

    let elsewhere = ["/Volumes/X/DiscoBar/build/DiscoBar.app", NSHomeDirectory() + "/Applications/DiscoBar.app", "/Volumes/X/Applications/DiscoBar.app",
                     "/private/var/folders/a/AppTranslocation/B/d/DiscoBar.app", "/ApplicationsX/DiscoBar.app", "/Applications", "/Applications/bin"]
    check(elsewhere.allSatisfy { path in allStatuses.allSatisfy { status in [true, false].allSatisfy { listed in
        let state = login(status, path, listed: listed)
        return !state.isEnabled && state.click == .nothing && state.toolTip != nil && state.isChecked == (status == .enabled)
    } } }, "login outside /Applications: grey, with a reason and the real state")
    check(allStatuses.allSatisfy { login($0, "/Applications/Utility/DiscoBar.app") == login($0) }, "login in a subfolder of /Applications allowed")
}

private func testNotifications() {
    func state(_ authorization: UNAuthorizationStatus?, wanted: Bool, app: Bool = true) -> NotificationState {
        NotificationState(isApp: app, authorization: authorization, isWanted: wanted)
    }
    check(!Settings.notificationsEnabled, "notifications are off until the user asks for them")
    for wanted in [true, false] {
        let first = state(.notDetermined, wanted: wanted), denied = state(.denied, wanted: wanted)
        check(!first.isChecked && first.click == .ask, "notifications not asked yet: no check mark, click asks (wanted \(wanted))")
        check(!denied.isChecked && denied.click == .openSettings, "notifications denied: no false check mark, click opens System Settings (wanted \(wanted))")
        check(denied.title != first.title && denied.toolTip?.contains(tr("Impostazioni di Sistema > Notifiche", "System Settings > Notifications")) == true,
              "notifications denied: says so and where to change it (wanted \(wanted))")
        check(!state(nil, wanted: wanted).isEnabled && !state(nil, wanted: wanted).isChecked, "notifications unread permission: grey, no check mark (wanted \(wanted))")
        check(!state(.authorized, wanted: wanted, app: false).isEnabled && !state(.authorized, wanted: wanted, app: false).isChecked,
              "notifications outside an app: grey, no check mark (wanted \(wanted))")
    }
    for allowed in [UNAuthorizationStatus.authorized, .provisional] {
        check(state(allowed, wanted: true).isChecked && state(allowed, wanted: true).click == .turnOff, "notifications allowed and wanted: on (\(allowed.rawValue))")
        check(!state(allowed, wanted: false).isChecked && state(allowed, wanted: false).click == .turnOn, "notifications allowed but not wanted: off (\(allowed.rawValue))")
    }
    check(state(UNAuthorizationStatus(rawValue: 99), wanted: true) == .denied, "notifications unknown answer from macOS: not on")
}

private func testSingleInstance() {
    func copy(_ pid: pid_t, _ start: TimeInterval) -> SingleInstance.Copy { .init(pid: pid, path: "/\(pid)", start: start) }
    let a = copy(50, 10), b = copy(40, 20), c = copy(60, 20)
    check(SingleInstance.older(than: a, among: []) == nil && SingleInstance.older(than: a, among: [a]) == nil, "single copy stays open")
    check(SingleInstance.older(than: b, among: [a, b]) == a && SingleInstance.older(than: a, among: [a, b]) == nil, "two copies: only the first stays")
    check(SingleInstance.older(than: c, among: [b, c]) == b && SingleInstance.older(than: b, among: [b, c]) == nil, "same start time: never both closed, never both open")
    check([a, b, c].filter { SingleInstance.older(than: $0, among: [c, b, a]) == nil } == [a] && SingleInstance.older(than: c, among: [c, b, a]) == a,
          "three copies: exactly one stays, and the others name it")
    let age = SingleInstance.startTime(getpid()).map { Date().timeIntervalSince1970 - $0 }
    check(age.map { $0 >= 0 && $0 < 600 } == true && SingleInstance.startTime(-1) == nil, "start time read from the kernel, nil without a process")
}

func runMenuStateTests() {
    testLoginItem()
    testNotifications()
    testSingleInstance()
}
