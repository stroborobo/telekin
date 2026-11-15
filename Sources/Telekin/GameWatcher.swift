import AppKit
import TelekinCore

/// Tells whether any running app declares a games category in its Info.plist
/// (`LSApplicationCategoryType`), frontmost or not. No private API, no
/// permission: running applications and their bundles' Info.plist only.
final class GameWatcher {
    private var observers: [NSObjectProtocol] = []
    private var running = false
    private let onChange: (Bool) -> Void

    init(onChange: @escaping (Bool) -> Void) { self.onChange = onChange }

    func start() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.refresh()
            })
        }
        refresh()
    }

    /// Recomputed from the list each time, so a missed notification can't leave the state wrong.
    private func refresh() {
        let now = Self.anyGameRunning()
        guard now != running else { return }
        running = now
        onChange(now)
    }

    static func anyGameRunning() -> Bool {
        NSWorkspace.shared.runningApplications.contains { !$0.isTerminated && isGameCategory(category(of: $0)) }
    }

    /// Unreadable counts as no category.
    static func category(of app: NSRunningApplication) -> String? {
        guard let url = app.bundleURL else { return nil }
        return Bundle(url: url)?.object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String
    }
}
