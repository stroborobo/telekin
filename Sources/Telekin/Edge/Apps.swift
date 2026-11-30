import AppKit
import TelekinCore
import UniformTypeIdentifiers

extension UTType {
    /// A dragged mapping row: its id, visible to Telekin's own process only (`only_its_own_row`). Declared in
    /// Info.plist; nothing from another app conforms to it, so such a drag is refused. Here, not in the views:
    /// they use it as `.mappingRow` without importing the framework.
    static let mappingRow = UTType(exportedAs: "de.kbct.telekin.mapping-row")
}

/// Reports the app in front, as macOS names it (the one whose menu bar shows): once at start, then on every
/// activation. Lives as long as the app.
final class FrontApp {
    private var observer: NSObjectProtocol?
    private let onChange: (String?) -> Void
    /// The app last reported, so `refresh` reports only a change.
    private var reported: String?

    init(onChange: @escaping (String?) -> Void) { self.onChange = onChange }

    func start() {
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            self?.reported = app?.bundleIdentifier
            self?.onChange(app?.bundleIdentifier)
        }
        reported = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        onChange(reported)
    }

    /// Reads the app in front again and reports it when it changed: Telekin has no Dock icon, and whether macOS
    /// posts an activation for the app the user is back in after Settings closes is unverified.
    func refresh() {
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        guard front != reported else { return }
        reported = front
        onChange(front)
    }
}

/// The running apps and their icons, for the scope bar.
enum AppCatalog {
    /// Telekin's own bundle identifier: never a known app.
    static var own: String? { Bundle.main.bundleIdentifier }

    /// The running apps that have a Dock icon and a bundle identifier.
    static func running() -> [RunningApp] {
        NSWorkspace.shared.runningApplications.compactMap { app in
            guard app.activationPolicy == .regular, !app.isTerminated, let id = app.bundleIdentifier else { return nil }
            return RunningApp(bundleID: id, name: app.localizedName ?? id, isGame: isGameCategory(GameWatcher.category(of: app)))
        }
    }

    /// Calls `onChange` whenever an app starts or quits. Lives as long as the app.
    static func watch(onChange: @escaping () -> Void) {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { _ in onChange() }
        }
    }

    /// The icons of `bundleIDs` and the generic one. Read when the apps can change, not by a view.
    static func directory(of bundleIDs: [String]) -> AppDirectory {
        let workspace = NSWorkspace.shared
        var icons: [String: NSImage] = [:]
        for id in bundleIDs {
            guard let url = workspace.urlForApplication(withBundleIdentifier: id) else { continue }
            icons[id] = workspace.icon(forFile: url.path)
        }
        return AppDirectory(icons: icons, fallback: workspace.icon(for: .applicationBundle))
    }
}
