import AppKit

/// Finestra "Cronologia": tutte le versioni con tutte le modifiche. I testi sono in VersionHistory.swift.
/// È un'unica area di testo: si scorre da tastiera, si può selezionare e VoiceOver la legge dall'inizio alla fine.
enum VersionHistoryWindow {
    private static let panel = makePanel()

    static func show() { panel.present() }

    private static func makePanel() -> ClosablePanel {
        let p = ClosablePanel(title: tr("Cronologia", "Version history"), size: NSSize(width: 540, height: 640), resizable: true)
        p.contentMinSize = NSSize(width: 380, height: 300)
        let content = p.contentView!

        let summary = NSTextField(wrappingLabelWithString: Release.summary(of: .current))
        summary.font = .systemFont(ofSize: 13, weight: .semibold)
        summary.isSelectable = false

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.borderType = .noBorder
        let text = HistoryTextView(frame: NSRect(x: 0, y: 0, width: 540, height: 400))
        text.isEditable = false
        text.isRichText = true
        text.autoresizingMask = .width
        text.isVerticallyResizable = true
        text.textContainerInset = NSSize(width: 14, height: 14)
        text.textContainer?.widthTracksTextView = true
        text.backgroundColor = .textBackgroundColor
        text.textStorage?.setAttributedString(history(current: AppVersion.current.number))
        text.setAccessibilityLabel(tr("Elenco delle versioni", "List of versions"))
        scroll.documentView = text

        // Le due righe fanno capire che il testo continua.
        let above = NSBox(), below = NSBox()
        above.boxType = .separator
        below.boxType = .separator
        let close = p.makeCloseButton()
        for view in [summary, above, scroll, below, close] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        NSLayoutConstraint.activate([
            summary.topAnchor.constraint(equalTo: content.topAnchor, constant: 14),
            summary.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 18),
            summary.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -18),
            above.topAnchor.constraint(equalTo: summary.bottomAnchor, constant: 12),
            above.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            above.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: above.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: below.topAnchor),
            below.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            below.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            below.bottomAnchor.constraint(equalTo: close.topAnchor, constant: -12),
            close.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            close.widthAnchor.constraint(greaterThanOrEqualToConstant: 96),
            close.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -14)
        ])
        p.initialFirstResponder = text
        return p
    }

    /// Solo colori di sistema, che seguono l'aspetto chiaro o scuro.
    private static func history(current: String?) -> NSAttributedString {
        let result = NSMutableAttributedString()
        func add(_ string: String, _ font: NSFont, _ paragraph: NSParagraphStyle,
                 _ color: NSColor = .labelColor, on background: NSColor? = nil) {
            var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .paragraphStyle: paragraph]
            attributes[.backgroundColor] = background
            result.append(NSAttributedString(string: string, attributes: attributes))
        }
        let bullet = paragraph(after: 5)
        bullet.headIndent = 14
        bullet.tabStops = [NSTextTab(textAlignment: .left, location: 14)]

        for (index, release) in Release.all.enumerated() {
            let heading = paragraph(before: index == 0 ? 0 : 20, after: 2)
            add("v" + release.version, .boldSystemFont(ofSize: 17), heading)
            if release.version == current {
                add("  ", .systemFont(ofSize: 11), heading)
                add("\u{2002}" + tr("ATTUALE", "CURRENT") + "\u{2002}", .boldSystemFont(ofSize: 11), heading, .textBackgroundColor, on: .labelColor)
            }
            add("  " + release.date.text() + "\n", .systemFont(ofSize: 13), heading, .secondaryLabelColor)
            add(release.title.text() + "\n", .systemFont(ofSize: 13, weight: .semibold), paragraph(after: 7))
            for change in release.changes { add("•\t" + change.text() + "\n", .systemFont(ofSize: 13), bullet) }
        }
        result.deleteCharacters(in: NSRange(location: result.length - 1, length: 1))    // ultimo a capo
        return result
    }

    private static func paragraph(before: CGFloat = 0, after: CGFloat) -> NSMutableParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.paragraphSpacingBefore = before
        style.paragraphSpacing = after
        style.lineSpacing = 1.5
        return style
    }
}

/// Frecce, Pagina su/giù, Inizio e Fine scorrono già. Qui si aggiungono la barra spaziatrice, che scorre
/// di una pagina, e Invio, che un'area di testo altrimenti ignora: preme "Chiudi".
private final class HistoryTextView: NSTextView {
    override func keyDown(with event: NSEvent) {
        switch event.charactersIgnoringModifiers {
        case " ": scrollPageDown(nil)
        case "\r": window?.defaultButtonCell?.performClick(nil)
        default: super.keyDown(with: event)
        }
    }
}
