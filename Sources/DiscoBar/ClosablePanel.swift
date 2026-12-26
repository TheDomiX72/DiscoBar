import AppKit

/// Pannello che si chiude con il pulsante rosso, con "Chiudi" o con Esc.
/// Non è modale: l'app continua ad aggiornarsi in background.
final class ClosablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { close() }   // Esc

    convenience init(title: String, size: NSSize, resizable: Bool = false) {
        self.init(contentRect: NSRect(origin: .zero, size: size),
                  styleMask: resizable ? [.titled, .closable, .resizable] : [.titled, .closable],
                  backing: .buffered, defer: false)
        self.title = title
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        level = .floating
    }

    func makeCloseButton() -> NSButton {
        let button = NSButton(title: tr("Chiudi", "Close"), target: self, action: #selector(performClose(_:)))
        button.bezelStyle = .rounded
        button.keyEquivalent = "\r"
        return button
    }

    func present() {
        if !isVisible { center() }
        // App "accessoria" (senza Dock): va portata in primo piano a mano.
        if #available(macOS 14.0, *) { NSApp.activate() }
        else { NSApp.activate(ignoringOtherApps: true) }
        makeKeyAndOrderFront(nil)
    }
}
