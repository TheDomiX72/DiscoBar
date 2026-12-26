import AppKit
import ServiceManagement

final class MenuController: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()
    private let scanner = VolumeScanner()
    private let resourceMonitor = ResourceFooterMonitor()
    private var resourceFooter: ResourceFooterView?
    private let queue = DispatchQueue(label: "discobar.scan", qos: .utility)
    private let alerts = LowSpaceMonitor()
    private var timer: DispatchSourceTimer?
    private var pendingSystemUpdate: DispatchWorkItem?
    private var volumes: [VolumeInfo] = []
    private var menuIsOpen = false
    private var iconCache: [String: NSImage] = [:]
    private var rowViews: [String: VolumeRowView] = [:]   // righe dei volumi nel menu corrente
    private var shownLayout: [String] = []                // struttura del menu mostrato (id|tipo)
    private let labTitle = "DiscoBar LAB · " + tr("sola lettura", "read-only")

    deinit {
        resourceMonitor.stop()
        timer?.cancel()
        pendingSystemUpdate?.cancel()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    // MARK: - Avvio
    func start() {
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu
        statusItem.button?.image = NSImage(systemSymbolName: "internaldrive", accessibilityDescription: "DiscoBar")
        statusItem.button?.imagePosition = .imageLeading
        if AppMode.isLab { statusItem.button?.toolTip = labTitle }

        // Aggiornamento a eventi: nessun polling per mount/unmount/rinomina/risveglio.
        let nc = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification,
                     NSWorkspace.didRenameVolumeNotification, NSWorkspace.didWakeNotification] {
            nc.addObserver(self, selector: #selector(systemChanged), name: name, object: nil)
        }

        queue.async { [weak self] in
            self?.scanner.reloadTimeMachine()
            self?.scanner.reloadAPFSRoles()
            self?.scanOnQueue()
        }

        // Unico timer: serve solo a tenere aggiornato lo spazio libero. Tolleranza ampia = coalescing, poca energia.
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + 30, repeating: 30, leeway: .seconds(10))
        t.setEventHandler { [weak self] in self?.scanOnQueue() }
        t.resume()
        timer = t
    }

    // MARK: - Aggiornamento dati
    @objc private func systemChanged() {
        // Coalesce bursts from mount/unmount and wake into one re-scan.
        pendingSystemUpdate?.cancel()
        let update = DispatchWorkItem { [weak self] in
            self?.scanner.reloadTimeMachine()
            self?.scanner.reloadAPFSRoles()
            self?.scanOnQueue()
        }
        pendingSystemUpdate = update
        queue.asyncAfter(deadline: .now() + 0.6, execute: update)
    }

    private func refresh() {
        queue.async { [weak self] in self?.scanOnQueue() }
    }

    /// Da chiamare solo sulla coda `queue`.
    private func scanOnQueue() {
        let result = scanner.scan()
        DispatchQueue.main.async { [weak self] in self?.apply(result) }
    }

    private func apply(_ new: [VolumeInfo]) {
        let changed = new != volumes
        volumes = new
        // Il timer di 30 s deve continuare a valutare gli avvisi, ma non serve
        // ricreare il titolo e filtrare le icone se nulla è cambiato.
        guard changed else {
            alerts.evaluate(new)
            return
        }
        let activeIDs = Set(new.map(\.id))
        iconCache = iconCache.filter { activeIDs.contains($0.key) }
        updateTitle()
        alerts.evaluate(new)
        if menuIsOpen { refreshOpenMenu() }
    }

    private func layout(_ vs: [VolumeInfo]) -> [String] { vs.map { "\($0.id)|\($0.kind.rawValue)" } }

    /// Menu aperto: mai ricostruirlo (le righe si sposterebbero sotto il cursore).
    /// Si aggiornano solo i valori in place; cambi strutturali aspettano la prossima apertura.
    private func refreshOpenMenu() {
        guard layout(volumes) == shownLayout else { return }
        refreshRows()
    }

    private func refreshRows() {
        let selected = titleVolume?.id
        for v in volumes {
            rowViews[v.id]?.configure(v, icon: icon(for: v), selected: v.id == selected, toolTip: rowToolTip(v))
        }
    }

    /// Volume mostrato nella barra: scelta dell'utente, altrimenti disco di avvio.
    private var titleVolume: VolumeInfo? {
        volumes.first { $0.id == Settings.titleVolumeID }
            ?? volumes.first { $0.isStartup }
            ?? volumes.first
    }

    private func updateTitle() {
        guard let button = statusItem.button else { return }
        guard let v = titleVolume else {
            button.attributedTitle = NSAttributedString(string: AppMode.isLab ? " LAB" : "")
            button.toolTip = AppMode.isLab ? "DiscoBar LAB · " + tr("nessun volume", "no volumes") : nil
            return
        }
        var attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        ]
        if v.isLow { attrs[.foregroundColor] = NSColor.systemRed }
        button.attributedTitle = NSAttributedString(
            string: (AppMode.isLab ? " LAB · " : " ") + Fmt.bytes(v.free), attributes: attrs)
        button.toolTip = (AppMode.isLab ? labTitle + "\n" : "") + tooltip(v)
    }

    private func tooltip(_ v: VolumeInfo) -> String {
        let pct = Int((1 - v.freeFraction) * 100)
        return "\(v.name): \(Fmt.bytes(v.free)) " + tr("liberi su", "free of") + " \(Fmt.bytes(v.total)) (\(pct)% " + tr("usato", "used") + ")"
    }

    private func rowToolTip(_ v: VolumeInfo) -> String {
        var t = tooltip(v)
        switch v.timeMachineProtection {
        case .protected: t += "\n" + tr("Destinazione Time Machine", "Time Machine destination")
        case .unknown: t += "\n" + tr("Protezione Time Machine non verificata", "Time Machine protection not verified")
        case .notProtected: break
        }
        return t
    }

    // MARK: - NSMenuDelegate
    func menuNeedsUpdate(_ menu: NSMenu) { rebuildMenu() }
    func menuWillOpen(_ menu: NSMenu) {
        menuIsOpen = true
        if let footer = resourceFooter { resourceMonitor.start(view: footer) }
        refresh()
    }
    func menuDidClose(_ menu: NSMenu) {
        menuIsOpen = false
        resourceMonitor.stop()
    }

    // MARK: - Costruzione menu
    private func rebuildMenu() {
        menu.removeAllItems()
        rowViews.removeAll()
        if AppMode.isLab {
            menu.addItem(header(labTitle))
            menu.addItem(.separator())
        }
        shownLayout = layout(volumes)

        let groups: [(VolumeInfo.Kind, String)] = [
            (.local, tr("Archiviazione locale", "Local Storage")),
            (.external, tr("Archiviazione esterna", "External Storage")),
            (.network, tr("Archiviazione di rete", "Network Storage")),
            (.diskImage, tr("Immagini disco", "Disk Images")),
            (.optical, tr("Unità ottica", "Optical Drive"))
        ]
        for (kind, title) in groups {
            let vs = volumes.filter { $0.kind == kind }
            guard !vs.isEmpty else { continue }
            menu.addItem(header(title))
            vs.forEach { menu.addItem(volumeItem($0)) }
        }
        if volumes.isEmpty { menu.addItem(header(tr("Lettura dei dischi…", "Reading disks…"))) }

        menu.addItem(.separator())

        let ejectAllItem = makeItem(tr("Espelli tutti i dischi esterni", "Eject All External Disks"), #selector(ejectAll))
        ejectAllItem.isEnabled = !AppMode.isLab && UnmountAuthorizationPolicy.runtimeCertified
            && volumes.contains(where: isEjectAllTarget)
        ejectAllItem.toolTip = tr(
            "Espulsione multipla sospesa finché l'inventario fisico non sarà certificato",
            "Bulk eject disabled until physical disk inventory is certified"
        )
        menu.addItem(ejectAllItem)

        // Alternativa alla selezione con l'icona di riga: elenco con spunta
        let barItem = NSMenuItem(title: tr("Mostra nella barra dei menu", "Show in Menu Bar"), action: nil, keyEquivalent: "")
        let barMenu = NSMenu()
        let current = titleVolume?.id
        for v in volumes {
            let i = makeItem(v.name, #selector(setTitleVolume(_:)))
            i.representedObject = v.id
            i.state = (v.id == current) ? .on : .off
            barMenu.addItem(i)
        }
        barItem.submenu = barMenu
        menu.addItem(barItem)

        menu.addItem(settingsItem())
        menu.addItem(.separator())

        // Valori automatici in fondo al menu, prima dell'azione Esci.
        // Il campionamento parte soltanto in menuWillOpen e termina in menuDidClose.
        let footer = ResourceFooterView(frame: .zero)
        resourceFooter = footer
        let item = NSMenuItem()
        item.isEnabled = false
        item.view = footer
        menu.addItem(item)

        // Esci deve rimanere l'ultima voce interattiva e l'ultima voce del menu.
        menu.addItem(.separator())
        let quit = makeItem(tr("Esci", "Quit"), #selector(quitApp))
        quit.keyEquivalent = "q"
        menu.addItem(quit)
    }

    private func settingsItem() -> NSMenuItem {
        let root = NSMenuItem(title: tr("Impostazioni", "Settings"), action: nil, keyEquivalent: "")
        let sub = NSMenu()
        sub.autoenablesItems = false   // altrimenti AppKit riattiva le voci con isEnabled = false

        let unitRoot = NSMenuItem(title: tr("Unità di misura", "Units"), action: nil, keyEquivalent: "")
        let unitMenu = NSMenu()
        for (u, t) in [(ByteUnit.decimal, tr("Decimale – 1 GB = 1000 MB (come il Finder)", "Decimal – 1 GB = 1000 MB (like Finder)")),
                       (ByteUnit.binary, tr("Binario – base 1024", "Binary – base 1024"))] {
            let i = makeItem(t, #selector(setUnit(_:)))
            i.tag = u.rawValue
            i.state = Settings.unit == u ? .on : .off
            unitMenu.addItem(i)
        }
        unitRoot.submenu = unitMenu
        sub.addItem(unitRoot)

        let lowRoot = NSMenuItem(title: tr("Avviso spazio in esaurimento", "Low-Space Warning"), action: nil, keyEquivalent: "")
        let lowMenu = NSMenu()
        for p in [0, 5, 10, 15, 20] {
            let i = makeItem(p == 0 ? tr("Disattivato", "Off") : tr("Sotto il \(p)% libero", "Below \(p)% free"), #selector(setThreshold(_:)))
            i.tag = p
            i.state = Settings.lowSpacePercent == p ? .on : .off
            lowMenu.addItem(i)
        }
        lowRoot.submenu = lowMenu
        sub.addItem(lowRoot)

        // Stessa condizione di LowSpaceMonitor. La preferenza salvata non cambia.
        let unavailable = AppMode.isLab || Bundle.main.bundleURL.pathExtension != "app"
        let notif = makeItem(tr("Notifiche", "Notifications"), #selector(toggleNotifications))
        if unavailable {
            notif.isEnabled = false
            notif.toolTip = tr("Non disponibile nel laboratorio", "Unavailable in the lab")
        } else {
            notif.state = Settings.notificationsEnabled ? .on : .off
        }
        sub.addItem(notif)

        let login = makeItem(tr("Apri al login", "Launch at Login"), #selector(toggleLogin))
        if unavailable {
            login.isEnabled = false
            login.toolTip = tr("Non disponibile nel laboratorio", "Unavailable in the lab")
        } else {
            let status = SMAppService.mainApp.status
            login.state = status == .enabled ? .on : .off
            if status == .requiresApproval {
                login.title = tr("Apri al login · approvazione richiesta", "Launch at Login · approval required")
                login.toolTip = tr("In attesa di autorizzazione in Impostazioni di Sistema > Generali > Elementi login",
                                   "Pending approval in System Settings > General > Login Items")
            }
        }
        sub.addItem(login)

        sub.addItem(.separator())
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
        sub.addItem(makeItem("DiscoBar " + tr("versione", "version") + " \(version)", #selector(showAbout)))

        root.submenu = sub
        return root
    }

    private func makeItem(_ title: String, _ action: Selector) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: "")
        i.target = self
        return i
    }

    private func header(_ title: String) -> NSMenuItem {
        let i = NSMenuItem()
        i.isEnabled = false
        i.attributedTitle = NSAttributedString(string: title.uppercased(), attributes: [
            .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
            .foregroundColor: NSColor.secondaryLabelColor
        ])
        return i
    }

    private func volumeItem(_ v: VolumeInfo) -> NSMenuItem {
        let id = v.id
        let row = VolumeRowView()
        row.onSelect = { [weak self] in self?.selectForMenuBar(id) }
        row.onOpen = { [weak self] in self?.openVolume(id) }
        row.onEject = { [weak self] onlyThis in self?.ejectFromRow(id, onlyThisVolume: onlyThis) }
        row.configure(v, icon: icon(for: v), selected: v.id == titleVolume?.id, toolTip: rowToolTip(v))
        if AppMode.isLab || !UnmountAuthorizationPolicy.runtimeCertified { row.onEject = nil }
        rowViews[id] = row

        let item = NSMenuItem()
        item.view = row
        return item
    }

    private func icon(for v: VolumeInfo) -> NSImage {
        if let c = iconCache[v.id] { return c }
        // Avoid asking Finder for icons on potentially stalled network shares on the UI thread.
        let img: NSImage
        if v.kind == .network {
            img = NSImage(systemSymbolName: "network", accessibilityDescription: v.name) ?? NSImage()
        } else {
            img = (NSWorkspace.shared.icon(forFile: v.url.path).copy() as? NSImage) ?? NSImage()
        }
        img.size = NSSize(width: 16, height: 16)
        iconCache[v.id] = img
        return img
    }

    // MARK: - Azioni sulle righe
    /// Clic sull'icona del disco: lo mostra nella barra dei menu (il menu resta aperto, la spunta si sposta).
    private func selectForMenuBar(_ id: String) {
        Settings.titleVolumeID = id
        updateTitle()
        refreshRows()
    }

    private func openVolume(_ id: String) {
        guard let v = volumes.first(where: { $0.id == id }) else { return }
        menu.cancelTracking()
        NSWorkspace.shared.open(v.url)
    }

    private func ejectFromRow(_ id: String, onlyThisVolume: Bool) {
        guard !AppMode.isLab,
              let v = volumes.first(where: { $0.id == id }), v.isEjectable else {
            NSSound.beep()
            return
        }
        menu.cancelTracking()
        // Disco intero (tutte le partizioni) salvo ⌥ o volume di rete, che non ha un "disco" da espellere.
        let whole = !onlyThisVolume && v.kind != .network
        unmount(v, wholeDisk: whole) { [weak self] error in
            guard let self else { return }
            if let error {
                self.showError(title: tr("Impossibile espellere \(v.name)", "Could not eject \(v.name)"),
                               details: error.localizedDescription)
            } else {
                self.alerts.notify(title: tr("\(v.name) espulso", "\(v.name) ejected"), body: self.successBody(v, whole))
            }
            self.refresh()
        }
    }

    private func successBody(_ v: VolumeInfo, _ whole: Bool) -> String {
        switch v.kind {
        case .network: return tr("Volume di rete scollegato.", "Network volume disconnected.")
        case .diskImage: return tr("Immagine disco smontata.", "Disk image unmounted.")
        default: return whole ? tr("Ora puoi scollegare il disco in sicurezza.", "It is now safe to disconnect the disk.")
                              : tr("Volume smontato.", "Volume unmounted.")
        }
    }

    private func isEjectAllTarget(_ v: VolumeInfo) -> Bool {
        EjectionSafetyPolicy.eligibleForBulkEject(
            isEjectable: v.isEjectable,
            isTimeMachine: v.timeMachineProtection.blocksEjection,
            isSupportedKind: v.kind == .external || v.kind == .diskImage || v.kind == .optical
        )
    }

    @objc private func ejectAll() {
        guard !AppMode.isLab, UnmountAuthorizationPolicy.runtimeCertified else { return }
        let targets = volumes.filter(isEjectAllTarget)
        guard !targets.isEmpty else { return }

        let prompt = NSAlert()
        prompt.messageText = tr("Espellere tutti i dischi esterni?", "Eject all external disks?")
        var message = tr("Verranno smontati i volumi esterni e le immagini disco. Salva i documenti aperti prima di continuare.",
                         "External volumes and disk images will be unmounted. Save open documents before continuing.")
        if volumes.contains(where: { $0.isTimeMachine && $0.isEjectable }) {
            message += "\n" + tr("Le destinazioni Time Machine sono escluse dall'espulsione multipla.",
                                    "Time Machine destinations are excluded from bulk ejection.")
        }
        if volumes.contains(where: { $0.timeMachineProtection == .unknown && $0.isEjectable }) {
            message += "\n" + tr("I volumi con protezione Time Machine non verificata sono esclusi.",
                                 "Volumes with unverified Time Machine protection are excluded.")
        }
        prompt.informativeText = message
        prompt.addButton(withTitle: tr("Espelli", "Eject"))
        prompt.addButton(withTitle: tr("Annulla", "Cancel"))
        guard prompt.runModal() == .alertFirstButtonReturn else { return }

        // Sequential: ejecting a whole disk can unmount several listed partitions.
        ejectSequentially(targets, index: 0, failures: [])
    }

    private func ejectSequentially(_ targets: [VolumeInfo], index: Int, failures: [String]) {
        guard index < targets.count else {
            if failures.isEmpty {
                alerts.notify(title: tr("Dischi esterni espulsi", "External disks ejected"),
                              body: tr("Operazione terminata.", "Operation finished."))
            } else {
                showError(title: tr("Espulsione incompleta", "Eject incomplete"),
                          details: failures.joined(separator: "\n"))
            }
            refresh()
            return
        }
        let v = targets[index]
        // Another selected partition may already have been detached by a prior whole-disk eject.
        let mounted = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil,
                                                              options: []) ?? []
        guard mounted.contains(where: { $0.standardizedFileURL == v.url.standardizedFileURL }) else {
            ejectSequentially(targets, index: index + 1, failures: failures)
            return
        }
        unmount(v, wholeDisk: true) { [weak self] error in
            var nextFailures = failures
            if let error { nextFailures.append("\(v.name): \(error.localizedDescription)") }
            self?.ejectSequentially(targets, index: index + 1, failures: nextFailures)
        }
    }

    /// Smonta (ed eventualmente espelle l'intero disco). Il completamento arriva sempre sul main thread.
    private func unmount(_ v: VolumeInfo, wholeDisk: Bool, completion: @escaping (Error?) -> Void) {
        guard !AppMode.isLab else {
            completion(NSError(domain: "DiscoBar.LAB", code: 1,
                               userInfo: [NSLocalizedDescriptionKey: tr("Espulsione disabilitata nel LAB", "Ejection disabled in the LAB build")]))
            return
        }
        // Fail closed in *every* build, including accidental DISCOBAR_PRODUCTION:
        // no verified device identity/comprehensive inventory is supplied yet.
        guard UnmountAuthorizationPolicy.permitsUnmount(
            isLab: AppMode.isLab,
            isEjectable: v.isEjectable,
            isProtected: v.timeMachineProtection.blocksEjection || v.isStartup || v.kind == .local,
            wholeDisk: wholeDisk,
            identityVerified: false,
            fullPhysicalInventoryVerified: false
        ) else {
            completion(NSError(domain: "DiscoBar.Safety", code: 2,
                               userInfo: [NSLocalizedDescriptionKey: tr(
                                "Espulsione sospesa: identità e inventario dei dischi non ancora verificati.",
                                "Ejection disabled: disk identity and inventory are not yet verified."
                               )]))
            return
        }
        let options: FileManager.UnmountOptions = wholeDisk ? [.allPartitionsAndEjectDisk] : []
        FileManager.default.unmountVolume(at: v.url, options: options) { error in
            // Report the actual Foundation error. Existence of the mount directory is not
            // reliable evidence that an unmount succeeded or failed.
            DispatchQueue.main.async { completion(error) }
        }
    }

    // MARK: - Azioni dei menu
    @objc private func setTitleVolume(_ s: NSMenuItem) {
        Settings.titleVolumeID = s.representedObject as? String
        updateTitle()
    }
    @objc private func setUnit(_ s: NSMenuItem) {
        Settings.unit = ByteUnit(rawValue: s.tag) ?? .decimal
        updateTitle()
        refreshRows()
    }
    @objc private func setThreshold(_ s: NSMenuItem) {
        Settings.lowSpacePercent = s.tag
        updateTitle()
        refreshRows()
        alerts.evaluate(volumes)
    }
    @objc private func toggleNotifications(_ s: NSMenuItem) { Settings.notificationsEnabled.toggle() }
    @objc private func toggleLogin(_ s: NSMenuItem) {
        guard !AppMode.isLab, Bundle.main.bundleURL.pathExtension == "app" else { return }
        do {
            if SMAppService.mainApp.status == .requiresApproval {
                SMAppService.openSystemSettingsLoginItems()
                return
            }
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            showError(title: tr("Apri al login non disponibile", "Launch at Login unavailable"),
                      details: error.localizedDescription + "\n" + tr(
                        "Verifica che DiscoBar sia in /Applications e controlla Impostazioni di Sistema > Generali > Elementi login.",
                        "Check that DiscoBar is in /Applications and review System Settings > General > Login Items."))
        }
    }

    private func showError(title: String, details: String) {
        let panel = NSAlert()
        panel.alertStyle = .warning
        panel.messageText = title
        panel.informativeText = details
        panel.addButton(withTitle: "OK")
        panel.runModal()
    }
    @objc private func showAbout() { AboutWindow.show() }
    @objc private func quitApp() { NSApp.terminate(nil) }
}
