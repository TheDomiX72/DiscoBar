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
    private let ejector = Ejector.system()
    private var isEjecting = false                        // una sola operazione alla volta, conferme comprese
    private var statusMessage: String?                    // avanzamento o esito, al posto dello spazio libero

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
            button.attributedTitle = NSAttributedString(string: statusMessage.map { " " + $0 } ?? "")
            button.toolTip = nil
            return
        }
        var attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        ]
        if v.isLow && statusMessage == nil { attrs[.foregroundColor] = NSColor.systemRed }
        button.attributedTitle = NSAttributedString(
            string: " " + (statusMessage ?? Fmt.bytes(v.free)), attributes: attrs)
        button.toolTip = tooltip(v)
    }

    private func tooltip(_ v: VolumeInfo) -> String {
        let pct = Int((1 - v.freeFraction) * 100)
        return "\(v.name): \(Fmt.bytes(v.free)) " + tr("liberi su", "free of") + " \(Fmt.bytes(v.total)) (\(pct)% " + tr("usato", "used") + ")"
    }

    private func rowToolTip(_ v: VolumeInfo) -> String {
        var t = tooltip(v)
        switch v.timeMachineProtection {
        case .protected: t += "\n" + tr("Usato da Time Machine: DiscoBar non lo espelle", "Used by Time Machine: DiscoBar does not eject it")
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
        ejectAllItem.isEnabled = !isEjecting && volumes.contains(where: isEjectAllTarget)
        ejectAllItem.toolTip = tr("Mostra prima l'elenco e chiede conferma. I dischi Time Machine sono esclusi.",
                                  "Shows the list and asks for confirmation first. Time Machine disks are excluded.")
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
            notif.toolTip = tr("Non disponibile in questa versione", "Unavailable in this build")
        } else {
            notif.state = Settings.notificationsEnabled ? .on : .off
        }
        sub.addItem(notif)

        let login = makeItem(tr("Apri al login", "Launch at Login"), #selector(toggleLogin))
        if unavailable {
            login.isEnabled = false
            login.toolTip = tr("Non disponibile in questa versione", "Unavailable in this build")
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

    // MARK: - Espulsione
    // Ogni operazione passa da Ejector: verifica, eventuale conferma, nuova verifica, azione.
    // Qui restano solo le domande e i messaggi. Un errore non viene mai ritentato.
    private func ejectFromRow(_ id: String, onlyThisVolume: Bool) {
        guard !isEjecting, let v = volumes.first(where: { $0.id == id }), v.offersEjection else {
            NSSound.beep()
            return
        }
        menu.cancelTracking()
        isEjecting = true
        ejector.plan(v.identity, onlyThisVolume: onlyThisVolume) { [weak self] result in
            guard let self else { return }
            switch result {
            case .failure(let refusal):
                self.finishEjecting()
                self.showError(title: self.notEjectedTitle(v.name), details: refusal.explanation)
            case .success(let plan):
                if plan.needsConfirmation, !self.confirmEjection(
                    title: tr("Espellere tutto il disco?", "Eject the whole disk?"), details: plan.confirmationDetails) {
                    self.finishEjecting()
                    return
                }
                self.perform(plan) { failure in
                    self.finishEjecting(message: failure == nil ? self.successTitle(plan) : nil)
                    if let failure {
                        self.showError(title: self.notEjectedTitle(plan.name), details: failure)
                    } else {
                        self.alerts.notify(title: self.successTitle(plan), body: self.successBody(v, plan))
                    }
                }
            }
        }
    }

    /// Esegue un piano già verificato. `failure` è la spiegazione per l'utente, nil se è andato tutto bene.
    private func perform(_ plan: EjectionPlan, completion: @escaping (_ failure: String?) -> Void) {
        showStatus(tr("Espulsione di", "Ejecting") + " \(plan.name.prefix(24))…")
        ejector.perform(plan) { [weak self] outcome in
            guard let self else { return }
            switch outcome {
            case .done: completion(nil)
            case .refused(let refusal): completion(refusal.explanation)
            case .failed(let error): completion(self.describe(error))
            case .incomplete(let names):
                completion(tr("Non scollegare il disco: questi volumi sono ancora montati: ",
                              "Do not disconnect the disk: these volumes are still mounted: ") + names.joined(separator: ", "))
            }
        }
    }

    /// Errore di macOS e, se lo comunica, l'app che sta usando il disco.
    private func describe(_ error: Error) -> String {
        var lines = [error.localizedDescription]
        if let pid = (error as NSError).userInfo[NSFileManagerUnmountDissentingProcessIdentifierErrorKey] as? NSNumber,
           let app = NSRunningApplication(processIdentifier: pid.int32Value)?.localizedName {
            lines.append(tr("Lo sta usando: ", "In use by: ") + app)
        }
        lines.append(tr("Non scollegare il disco. DiscoBar non forza mai l'espulsione.",
                        "Do not disconnect the disk. DiscoBar never forces an ejection."))
        return lines.joined(separator: "\n")
    }

    private func finishEjecting(message: String? = nil) {
        isEjecting = false
        showStatus(message)
        if message != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
                guard let self, self.statusMessage == message else { return }
                self.showStatus(nil)
            }
        }
        refresh()
    }

    private func showStatus(_ message: String?) {
        statusMessage = message
        updateTitle()
    }

    private func notEjectedTitle(_ name: String) -> String {
        tr("\(name) non è stato espulso", "\(name) was not ejected")
    }

    private func successTitle(_ plan: EjectionPlan) -> String {
        plan.wholeDisk ? tr("\(plan.name) espulso", "\(plan.name) ejected")
                       : tr("\(plan.name) smontato", "\(plan.name) unmounted")
    }

    private func successBody(_ v: VolumeInfo, _ plan: EjectionPlan) -> String {
        switch v.kind {
        case .network: return tr("Volume di rete scollegato.", "Network volume disconnected.")
        case .diskImage: return tr("Immagine disco smontata.", "Disk image unmounted.")
        default: return plan.wholeDisk ? tr("Ora puoi scollegare il disco in sicurezza.", "It is now safe to disconnect the disk.")
                                       : tr("Il disco è ancora collegato.", "The disk is still connected.")
        }
    }

    private func isBulkKind(_ v: VolumeInfo) -> Bool {
        v.kind == .external || v.kind == .diskImage || v.kind == .optical
    }

    /// I volumi con stato "sconosciuto" sono candidati: la verifica li esclude e ne spiega il motivo.
    private func isEjectAllTarget(_ v: VolumeInfo) -> Bool {
        EjectionSafetyPolicy.eligibleForBulkEject(isEjectable: v.isEjectable, isTimeMachine: v.isTimeMachine,
                                                  isSupportedKind: isBulkKind(v))
    }

    @objc private func ejectAll() {
        // Prima le immagini disco: il file può trovarsi su uno dei dischi da espellere.
        let targets = volumes.filter(isEjectAllTarget).sorted { $0.kind == .diskImage && $1.kind != .diskImage }
        guard !isEjecting, !targets.isEmpty else { return }
        let backups = volumes.filter { $0.isTimeMachine && isBulkKind($0) }.map { "• \($0.name): Time Machine" }

        isEjecting = true
        ejector.plans(targets.map { ($0.name, $0.identity) }) { [weak self] plans, skipped in
            guard let self else { return }
            let excluded = backups + skipped.map { "• \($0.name): \($0.refusal.explanation)" }
            guard !plans.isEmpty else {
                self.finishEjecting()
                self.showError(title: tr("Nessun disco da espellere", "No disks to eject"),
                               details: excluded.joined(separator: "\n"))
                return
            }
            var details = tr("Verranno espulsi, uno alla volta:", "These will be ejected, one at a time:")
                + "\n" + plans.map { "• " + $0.diskSummary }.joined(separator: "\n")
            if !excluded.isEmpty {
                details += "\n\n" + tr("Restano collegati:", "These stay connected:") + "\n" + excluded.joined(separator: "\n")
            }
            guard self.confirmEjection(title: tr("Espellere tutti i dischi esterni?", "Eject all external disks?"),
                                       details: details) else {
                self.finishEjecting()
                return
            }
            self.ejectSequentially(plans[...], total: plans.count, failures: [])
        }
    }

    private func ejectSequentially(_ plans: ArraySlice<EjectionPlan>, total: Int, failures: [String]) {
        guard let plan = plans.first else {
            let title = tr("Dischi espulsi: \(total)", "Disks ejected: \(total)")
            finishEjecting(message: failures.isEmpty ? title : nil)
            if failures.isEmpty {
                alerts.notify(title: title, body: tr("Operazione terminata.", "Operation finished."))
            } else {
                showError(title: tr("Alcuni dischi non sono stati espulsi", "Some disks were not ejected"),
                          details: failures.joined(separator: "\n\n"))
            }
            return
        }
        perform(plan) { [weak self] failure in
            self?.ejectSequentially(plans.dropFirst(), total: total,
                                    failures: failures + (failure.map { ["\(plan.name): \($0)"] } ?? []))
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
        // Senza Dock l'app non è in primo piano: la finestra resterebbe dietro le altre.
        NSApp.activate(ignoringOtherApps: true)
        panel.runModal()
    }

    private func confirmEjection(title: String, details: String) -> Bool {
        let prompt = NSAlert()
        prompt.messageText = title
        prompt.informativeText = details
        prompt.addButton(withTitle: tr("Espelli", "Eject"))
        prompt.addButton(withTitle: tr("Annulla", "Cancel"))
        NSApp.activate(ignoringOtherApps: true)
        return prompt.runModal() == .alertFirstButtonReturn
    }
    @objc private func showAbout() { AboutWindow.show() }
    @objc private func quitApp() { NSApp.terminate(nil) }
}
