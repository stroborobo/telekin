import AppKit

/// The menu bar item: Settings, About, Quit. Without the permission a warning
/// entry sits on top and the icon shows a warning.
final class StatusMenu: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let onSettings: () -> Void
    private let onQuit: () -> Void
    private lazy var warning = entry("Telekin can't send keys – Grant Permission…", #selector(grant))

    init(onSettings: @escaping () -> Void, onQuit: @escaping () -> Void) {
        self.onSettings = onSettings
        self.onQuit = onQuit
        super.init()
        let menu = NSMenu()
        menu.addItem(warning)
        menu.addItem(entry("Settings…", #selector(settings), key: ","))
        menu.addItem(entry("About Telekin", #selector(about)))
        menu.addItem(.separator())
        menu.addItem(entry("Quit Telekin", #selector(quit), key: "q"))
        item.menu = menu
        show(permissionGranted: true)
    }

    func show(permissionGranted: Bool) {
        warning.isHidden = permissionGranted
        item.button?.image = permissionGranted
            ? Self.icon
            : NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: "Telekin: permission missing")
    }

    /// Bo's menu bar icon as a template image, so macOS tints it for light
    /// and dark menu bars; the SF Symbol only if the resource is missing.
    private static let icon: NSImage? = {
        guard let url = Bundle.main.url(forResource: "MenuBarIcon", withExtension: "svg"),
              let image = NSImage(contentsOf: url)
        else { return NSImage(systemSymbolName: "gamecontroller", accessibilityDescription: "Telekin") }
        image.size = NSSize(width: 18, height: 18)
        image.isTemplate = true
        image.accessibilityDescription = "Telekin"
        return image
    }()

    @objc private func grant() { Permission.openSystemSettings() }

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
