import AppKit

AppLanguage.applyToSystemMessages()
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)   // nessuna icona nel Dock
app.run()
