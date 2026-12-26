import AppKit

/// Pannello "Info su DiscoBar": icona, versione e mese di rilascio, firma. Si chiude con il pulsante rosso,
/// con "Chiudi" o con Esc. Non è modale: l'app continua ad aggiornarsi in background.
private final class AboutPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { close() }   // Esc
}

enum AboutWindow {
    private static var panel: AboutPanel?

    static func show() {
        if panel == nil { panel = makePanel() }
        guard let p = panel else { return }
        if !p.isVisible { p.center() }
        activateApp()
        p.makeKeyAndOrderFront(nil)
    }

    private static func activateApp() {
        // App "accessoria" (senza Dock): va portata in primo piano a mano.
        if #available(macOS 14.0, *) { NSApp.activate() }
        else { NSApp.activate(ignoringOtherApps: true) }
    }

    private static func makePanel() -> AboutPanel {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "dev"
        let date = info?["DiscoBarReleaseDate"] as? String
        let titleText = (AppMode.isLab ? "DiscoBar LAB " : "DiscoBar ") + version
            + (date.map { " - \($0)" } ?? "")

        let size = NSSize(width: 320, height: 232)
        let p = AboutPanel(contentRect: NSRect(origin: .zero, size: size),
                           styleMask: [.titled, .closable], backing: .buffered, defer: false)
        p.title = tr("Info su DiscoBar", "About DiscoBar")
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false
        p.level = .floating
        let content = p.contentView!

        let icon = NSImageView(frame: NSRect(x: (size.width - 104) / 2, y: 112, width: 104, height: 104))
        icon.image = NSApp.applicationIconImage
        icon.imageScaling = .scaleProportionallyUpOrDown
        content.addSubview(icon)

        let title = NSTextField(labelWithString: titleText)
        title.font = .boldSystemFont(ofSize: 17)
        title.alignment = .center
        title.frame = NSRect(x: 10, y: 80, width: size.width - 20, height: 24)
        content.addSubview(title)

        let credit = NSTextField(labelWithString: "made with ❤️ by TheDomiX")
        credit.font = .systemFont(ofSize: 13)
        credit.textColor = .secondaryLabelColor
        credit.alignment = .center
        credit.frame = NSRect(x: 10, y: 54, width: size.width - 20, height: 20)
        content.addSubview(credit)

        let close = NSButton(title: tr("Chiudi", "Close"), target: p, action: #selector(NSWindow.performClose(_:)))
        close.bezelStyle = .rounded
        close.keyEquivalent = "\r"
        close.frame = NSRect(x: (size.width - 96) / 2, y: 14, width: 96, height: 28)
        content.addSubview(close)

        return p
    }
}
