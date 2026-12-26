import AppKit

/// Pannello "Info su DiscoBar": icona, versione e giorno di rilascio, firma.
/// La riga della versione apre la Cronologia.
enum AboutWindow {
    private static let actions = Actions()
    private static let panel = makePanel()

    static func show() { panel.present() }

    private final class Actions: NSObject {
        @objc func showHistory() { VersionHistoryWindow.show() }
    }

    private static func makePanel() -> ClosablePanel {
        let size = NSSize(width: 320, height: 256)
        let p = ClosablePanel(title: tr("Info su DiscoBar", "About DiscoBar"), size: size)
        let content = p.contentView!

        let icon = NSImageView(frame: NSRect(x: (size.width - 104) / 2, y: 138, width: 104, height: 104))
        icon.image = NSApp.applicationIconImage
        icon.imageScaling = .scaleProportionallyUpOrDown
        content.addSubview(icon)

        let title = NSTextField(labelWithString: "DiscoBar")
        title.font = .boldSystemFont(ofSize: 17)
        title.alignment = .center
        title.frame = NSRect(x: 10, y: 108, width: size.width - 20, height: 24)
        content.addSubview(title)

        let current = AppVersion.current
        let version = NSButton(title: "", target: actions, action: #selector(Actions.showHistory))
        version.isBordered = false
        version.attributedTitle = NSAttributedString(string: current.labelWithDate, attributes: [
            .font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.linkColor,
            .underlineStyle: NSUnderlineStyle.single.rawValue
        ])
        version.toolTip = tr("Apri la Cronologia", "Open the version history")
        version.setAccessibilityLabel(current.labelWithDate + ". " + tr("Apri la Cronologia", "Open the version history"))
        version.sizeToFit()
        version.frame = NSRect(x: (size.width - version.frame.width) / 2, y: 82, width: version.frame.width, height: 22)
        content.addSubview(version)

        let credit = NSTextField(labelWithString: "made with ❤️ by TheDomiX")
        credit.font = .systemFont(ofSize: 13)
        credit.textColor = .secondaryLabelColor
        credit.alignment = .center
        credit.frame = NSRect(x: 10, y: 54, width: size.width - 20, height: 20)
        content.addSubview(credit)

        let close = p.makeCloseButton()
        close.frame = NSRect(x: (size.width - 96) / 2, y: 14, width: 96, height: 28)
        content.addSubview(close)

        // Da tastiera: la barra spaziatrice apre la Cronologia, Invio chiude.
        p.initialFirstResponder = version
        return p
    }
}
