import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: MenuController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let other = SingleInstance.alreadyOpen() {
            if other.path != Bundle.main.bundlePath { warn(about: other) }
            NSApp.terminate(nil)
            return
        }
        controller = MenuController()
        controller?.start()
    }

    private func warn(about other: SingleInstance.Copy) {
        let panel = NSAlert()
        panel.messageText = tr("DiscoBar è già aperta", "DiscoBar is already open")
        panel.informativeText = tr("Copia aperta: ", "Open copy: ") + other.path
            + "\n" + tr("Questa copia si chiude: ", "This copy will close: ") + Bundle.main.bundlePath
            + "\n\n" + tr("Per usare questa, esci prima dall'altra. Se succede a ogni accesso, togli una delle due da Impostazioni di Sistema > Generali > Elementi login.",
                           "To use this one, quit the other first. If this happens at every login, remove one of them in System Settings > General > Login Items.")
        NSApp.activate(ignoringOtherApps: true)
        panel.runModal()
    }
}
