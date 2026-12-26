import AppKit

/// Pannello "Info su DiscoBar": icona, versione e giorno di rilascio, firma, collegamento per una birra.
/// La riga della versione apre la Cronologia.
enum AboutWindow {
    /// L'unico indirizzo web dell'app. Si apre nel browser e solo dopo un clic: DiscoBar non si collega a Internet.
    private static let beerPage = URL(string: "https://buymeacoffee.com/thedomix72")!
    private static let actions = Actions()
    private static let panel = makePanel()

    static func show() { panel.present() }

    private final class Actions: NSObject {
        @objc func showHistory() { VersionHistoryWindow.show() }
        @objc func openBeerPage() { NSWorkspace.shared.open(beerPage) }
    }

    private static func makePanel() -> ClosablePanel {
        let size = NSSize(width: 320, height: 282)
        let p = ClosablePanel(title: tr("Info su DiscoBar", "About DiscoBar"), size: size)
        let content = p.contentView!

        let icon = NSImageView(frame: NSRect(x: (size.width - 104) / 2, y: 164, width: 104, height: 104))
        icon.image = NSApp.applicationIconImage
        icon.imageScaling = .scaleProportionallyUpOrDown
        content.addSubview(icon)

        let title = NSTextField(labelWithString: "DiscoBar")
        title.font = .boldSystemFont(ofSize: 17)
        title.alignment = .center
        title.frame = NSRect(x: 10, y: 134, width: size.width - 20, height: 24)
        content.addSubview(title)

        let current = AppVersion.current
        let version = LinkButton(title: "", target: actions, action: #selector(Actions.showHistory))
        version.isBordered = false
        version.attributedTitle = NSAttributedString(string: current.labelWithDate, attributes: [
            .font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.linkColor,
            .underlineStyle: NSUnderlineStyle.single.rawValue
        ])
        version.toolTip = tr("Apri la Cronologia", "Open the version history")
        version.sizeToFit()
        version.frame = NSRect(x: (size.width - version.frame.width) / 2, y: 108, width: version.frame.width, height: 22)
        content.addSubview(version)

        let credit = NSTextField(labelWithString: "made with ❤️ by TheDomiX")
        credit.font = .systemFont(ofSize: 13)
        credit.textColor = .secondaryLabelColor
        credit.alignment = .center
        credit.frame = NSRect(x: 10, y: 80, width: size.width - 20, height: 20)
        content.addSubview(credit)

        let invitation = tr("Offrimi una birra", "Buy me a beer")
        let beerTitle = NSMutableAttributedString(string: invitation, attributes: [.underlineStyle: NSUnderlineStyle.single.rawValue])
        beerTitle.append(NSAttributedString(string: " 🍺"))
        beerTitle.addAttributes([.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.secondaryLabelColor],
                                range: NSRange(location: 0, length: beerTitle.length))
        let beer = LinkButton(title: "", target: actions, action: #selector(Actions.openBeerPage))
        beer.isBordered = false
        beer.attributedTitle = beerTitle
        beer.toolTip = tr("Apre una pagina web nel browser", "Opens a web page in your browser") + ": " + (beerPage.host ?? "")
        beer.setAccessibilityRole(.link)
        beer.setAccessibilityLabel(invitation)
        beer.sizeToFit()
        beer.frame = NSRect(x: (size.width - beer.frame.width) / 2, y: 54, width: beer.frame.width, height: 20)
        content.addSubview(beer)

        let close = p.makeCloseButton()
        close.frame = NSRect(x: (size.width - 96) / 2, y: 14, width: 96, height: 28)
        content.addSubview(close)

        // Da tastiera: Tab passa da una riga all'altra, la barra spaziatrice apre quella selezionata, Invio chiude.
        p.initialFirstResponder = version
        version.nextKeyView = beer
        beer.nextKeyView = close
        close.nextKeyView = version
        return p
    }
}

/// Tab raggiunge le due righe anche se in macOS la "Navigazione da tastiera" è spenta.
private final class LinkButton: NSButton {
    override var canBecomeKeyView: Bool { isEnabled && !isHiddenOrHasHiddenAncestor }

    // VoiceOver legge la cella del pulsante, non la vista: ruolo ed etichetta vanno dati a entrambe.
    override func setAccessibilityRole(_ role: NSAccessibility.Role?) {
        super.setAccessibilityRole(role)
        cell?.setAccessibilityRole(role)
    }
    override func setAccessibilityLabel(_ label: String?) {
        super.setAccessibilityLabel(label)
        cell?.setAccessibilityLabel(label)
    }
}
