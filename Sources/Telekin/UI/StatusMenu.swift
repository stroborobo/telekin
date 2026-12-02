import AppKit
import TelekinCore

/// The menu bar item. What its menu offers is described by the Core (`MenuBarMenu`); this builds the `NSMenu` and
/// shows a warning icon while the permission is missing.
final class StatusMenu: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let onSettings: () -> Void
    private let onGrant: () -> Void
    private let onQuit: () -> Void

    init(onSettings: @escaping () -> Void, onGrant: @escaping () -> Void, onQuit: @escaping () -> Void) {
        self.onSettings = onSettings
        self.onGrant = onGrant
        self.onQuit = onQuit
        super.init()
        show(permissionGranted: true)
    }

    /// The status item's frame on screen, which the connection overlay centres under.
    var itemFrame: NSRect? { item.button?.window?.frame }

    func show(permissionGranted: Bool) {
        let menu = NSMenu()
        for entry in MenuBarMenu.make(permissionGranted: permissionGranted).entries {
            switch entry {
            case let .item(item): menu.addItem(self.entry(item.title, selector(of: item.action)))
            case .divider: menu.addItem(.separator())
            }
        }
        item.menu = menu
        item.button?.image = permissionGranted
            ? Self.icon
            : NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: "Telekin: permission missing")
    }

    /// The menu bar icon as a template image, so macOS tints it for light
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

    private func selector(of action: MenuBarAction) -> Selector {
        switch action {
        case .grant: #selector(grant)
        case .settings: #selector(settings)
        case .about: #selector(about)
        case .quit: #selector(quit)
        }
    }

    @objc private func grant() { onGrant() }

    private func entry(_ title: String, _ action: Selector) -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: action, keyEquivalent: "")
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
