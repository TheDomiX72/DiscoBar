import AppKit

/// Riga di un volume nel menu:  [✓] [icona] Nome ........ 9,77 GB  7% libero  [⏏]
///  - clic sull'icona  → mostra questo disco nella barra dei menu
///  - clic sulla riga  → apre il volume nel Finder
///  - clic su ⏏        → espelle il disco (⌥-clic: smonta solo questo volume)
final class VolumeRowView: NSView {
    static let width: CGFloat = 360
    static let height: CGFloat = 24

    var onSelect: (() -> Void)?
    var onOpen: (() -> Void)?
    var onEject: ((_ onlyThisVolume: Bool) -> Void)?

    private let check = NSImageView()
    private let iconButton = NSButton()
    private let nameLabel = NSTextField(labelWithString: "")
    private let infoLabel = NSTextField(labelWithString: "")
    private let ejectButton = NSButton()

    private var volume: VolumeInfo?
    private var icon: NSImage?
    private var selected = false
    private var hovered = false { didSet { render(); needsDisplay = true } }
    private var tracking: NSTrackingArea?

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: Self.width, height: Self.height))

        check.frame = NSRect(x: 5, y: 6, width: 12, height: 12)
        check.image = NSImage(systemSymbolName: "checkmark", accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 10, weight: .bold))
        addSubview(check)

        iconButton.frame = NSRect(x: 20, y: 2, width: 20, height: 20)
        iconButton.isBordered = false
        iconButton.imagePosition = .imageOnly
        iconButton.imageScaling = .scaleProportionallyDown
        iconButton.target = self
        iconButton.action = #selector(iconClicked)
        iconButton.toolTip = tr("Mostra questo disco nella barra dei menu", "Show this disk in the menu bar")
        addSubview(iconButton)

        nameLabel.frame = NSRect(x: 46, y: 4, width: 140, height: 16)
        nameLabel.cell?.lineBreakMode = .byTruncatingTail
        addSubview(nameLabel)

        infoLabel.frame = NSRect(x: 188, y: 4, width: 138, height: 16)
        infoLabel.alignment = .right
        addSubview(infoLabel)

        ejectButton.frame = NSRect(x: 332, y: 2, width: 20, height: 20)
        ejectButton.isBordered = false
        ejectButton.imagePosition = .imageOnly
        ejectButton.image = NSImage(systemSymbolName: "eject.fill", accessibilityDescription: tr("Espelli", "Eject"))?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold))
        ejectButton.target = self
        ejectButton.action = #selector(ejectClicked)
        ejectButton.toolTip = tr("Espelli il disco (⌥-clic: smonta solo questo volume)",
                                 "Eject disk (⌥-click: unmount this volume only)")
        addSubview(ejectButton)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non supportato") }

    // MARK: - Contenuto
    func configure(_ v: VolumeInfo, icon: NSImage, selected: Bool, toolTip: String) {
        volume = v
        self.icon = icon
        self.selected = selected
        self.toolTip = toolTip
        render()
    }

    private func render() {
        guard let v = volume else { return }
        let primary: NSColor = hovered ? .selectedMenuItemTextColor : .labelColor
        let secondary: NSColor = hovered ? .selectedMenuItemTextColor : .secondaryLabelColor
        let alert: NSColor = hovered ? .selectedMenuItemTextColor : .systemRed
        let low = v.isLow

        check.isHidden = !selected
        check.contentTintColor = primary
        iconButton.image = icon

        // Nome (+ etichetta secondaria per Time Machine / sola lettura)
        let nameFont = NSFont.systemFont(ofSize: 13, weight: selected ? .semibold : .regular)
        let name = NSMutableAttributedString(string: v.name, attributes: [.font: nameFont, .foregroundColor: primary])
        var tags: [String] = []
        if v.isTimeMachine { tags.append("Time Machine") }
        if v.isReadOnly { tags.append(tr("sola lettura", "read-only")) }
        if !tags.isEmpty {
            name.append(NSAttributedString(string: "  " + tags.joined(separator: " · "),
                                           attributes: [.font: NSFont.systemFont(ofSize: 10), .foregroundColor: secondary]))
        }
        nameLabel.attributedStringValue = name

        // Spazio libero + percentuale
        let big = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        let small = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        let info = NSMutableAttributedString(string: Fmt.bytes(v.free),
                                             attributes: [.font: big, .foregroundColor: low ? alert : primary])
        info.append(NSAttributedString(string: "  " + percentFree(v) + " " + tr("libero", "free"),
                                       attributes: [.font: small, .foregroundColor: low ? alert : secondary]))
        infoLabel.attributedStringValue = info

        ejectButton.isHidden = AppMode.isLab || !UnmountAuthorizationPolicy.runtimeCertified
            || !v.isEjectable || v.timeMachineProtection.blocksEjection || v.isStartup || v.kind == .local
        ejectButton.contentTintColor = hovered ? .selectedMenuItemTextColor : .secondaryLabelColor
    }

    private func percentFree(_ v: VolumeInfo) -> String {
        let p = v.freeFraction * 100
        if v.free == 0 { return "0%" }
        return p < 1 ? "<1%" : "\(Int(p.rounded()))%"
    }

    // MARK: - Azioni
    @objc private func iconClicked() { onSelect?() }
    @objc private func ejectClicked() { onEject?(NSEvent.modifierFlags.contains(.option)) }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let p = convert(point, from: superview)
        for b in [iconButton, ejectButton] where !b.isHidden && b.frame.contains(p) { return b }
        return bounds.contains(p) ? self : nil
    }

    override func mouseDown(with event: NSEvent) {}          // il clic vale al rilascio
    override func mouseUp(with event: NSEvent) { onOpen?() }

    // MARK: - Evidenziazione al passaggio del mouse
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let t = tracking { removeTrackingArea(t) }
        let t = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                               owner: self, userInfo: nil)
        addTrackingArea(t)
        tracking = t
    }

    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }

    override func draw(_ dirtyRect: NSRect) {
        guard hovered else { return }
        NSColor.controlAccentColor.setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 5, dy: 1), xRadius: 5, yRadius: 5).fill()
    }
}
