import AppKit

/// The menu bar item: Settings, About, Quit.
final class StatusMenu: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let onSettings: () -> Void
    private let onQuit: () -> Void

    init(onSettings: @escaping () -> Void, onQuit: @escaping () -> Void) {
        self.onSettings = onSettings
        self.onQuit = onQuit
        super.init()
        item.button?.image = NSImage(systemSymbolName: "gamecontroller", accessibilityDescription: "Telekin")
        let menu = NSMenu()
        menu.addItem(entry("Settings…", #selector(settings), key: ","))
        menu.addItem(entry("About Telekin", #selector(about)))
        menu.addItem(.separator())
        menu.addItem(entry("Quit Telekin", #selector(quit), key: "q"))
        item.menu = menu
    }

    private func entry(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: action, keyEquivalent: key)
        entry.target = self
        return entry
    }

    @objc private func settings() { onSettings() }

    @objc private func about() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(nil)
    }

    @objc private func quit() { onQuit() }
}
