import Combine
import Foundation
import TelekinCore

/// Holds the app state, runs every event through the core reducer, hands the
/// outputs to the shell and saves the settings when they change.
final class Store: ObservableObject {
    // No @Published: the views must hear of a change only while Settings is open (R8). The window is only hidden on
    // close (AD-7), so its views stay subscribed; measured on 1.4.1 every controller input re-rendered them (~60 % CPU).
    private(set) var state: AppState { willSet { if settingsShown, viewsHear(of: state, newValue) { notifyViews() } } }
    /// Shown on top of Settings: the settings file could not be read or saved.
    private(set) var storageError: String? { willSet { notifyViews() } }
    /// The running apps with a Dock icon, read when they can change (an app starts or quits, Settings opens) and
    /// handed to the views as a value: a view body runs no system query (R8).
    private(set) var runningApps: [RunningApp] { willSet { notifyViews() } }
    /// The apps' icons, as values, read with the running apps (R8: no closure in a view reaches the system).
    private(set) var directory: AppDirectory { willSet { notifyViews() } }

    /// A row the list should show the user (layers.follow_row): select it,
    /// scroll to it, highlight it, and for a new row focus "Choose Action".
    /// The Core decides (`Output.followRow`); the token makes the same row count again.
    struct Follow: Equatable {
        let rowID: UUID
        let focusAction: Bool
        let token = UUID()
    }
    private(set) var follow: Follow? { willSet { notifyViews() } }

    /// Whether the Settings window is on screen. While it isn't, nothing is published to its views.
    private(set) var settingsShown: Bool
    /// How often the views were told of a change; a test reads it.
    private(set) var viewNotifications = 0

    /// Fires when a closed Settings window is opened again, so the view can apply the
    /// initial selection anew; rebuilding the view for that costs ~0.4 s.
    let settingsReopened = PassthroughSubject<Void, Never>()

    private let file: SettingsFile
    /// False while an unreadable settings file is still in place: saving would overwrite it.
    private let canSave: Bool
    /// What a gamepad's device described last: a cache, lost without a message when it can't be read or written.
    private let labelCache: LabelCacheFile
    var perform: (Output) -> Void = { _ in }

    init(file: SettingsFile, labelCache: LabelCacheFile, ownBundleID: String?) {
        self.file = file
        self.labelCache = labelCache
        let loaded = file.load()
        canSave = loaded.canSave
        state = AppState(settings: loaded.devices, apps: loaded.apps, rememberedLabels: labelCache.load(),
                         ownBundleID: ownBundleID)
        storageError = loaded.error
        runningApps = []
        directory = .none
        settingsShown = false
        if let error = loaded.error { log(error) }
    }

    /// For previews: a fixed state, saved nowhere useful.
    init(previewing state: AppState, runningApps: [RunningApp] = [], directory: AppDirectory = .none) {
        self.runningApps = runningApps
        self.directory = directory
        settingsShown = true
        canSave = true
        file = SettingsFile(url: FileManager.default.temporaryDirectory.appendingPathComponent("telekin-preview.json"))
        labelCache = LabelCacheFile(url: FileManager.default.temporaryDirectory.appendingPathComponent("telekin-preview-labels.json"))
        self.state = state
    }

    private func notifyViews() {
        guard settingsShown else { return }
        viewNotifications += 1
        objectWillChange.send()
    }

    /// The window opens or closes. Opening tells the views once, so they show the current state at once; the view
    /// itself is not rebuilt (AD-7).
    func setSettingsShown(_ shown: Bool, runningApps apps: [RunningApp], directory icons: AppDirectory = .none) {
        guard shown != settingsShown else { return }
        if shown {
            runningApps = apps
            directory = icons
            settingsShown = true
            viewNotifications += 1
            objectWillChange.send()
        } else {
            settingsShown = false
        }
    }

    /// An app started or quit.
    func setRunningApps(_ apps: [RunningApp], directory icons: AppDirectory) {
        guard apps != runningApps else { return }
        runningApps = apps
        directory = icons
    }

    func send(_ event: Event) {
        let (next, outputs) = reduce(state, event, now: Date())
        let changed = next.settings != state.settings || next.apps != state.apps
        state = next
        for output in outputs {
            if case let .followRow(rowID, focusAction) = output {
                follow = Follow(rowID: rowID, focusAction: focusAction)
            } else if case let .rememberLabels(cache) = output {
                do { try labelCache.save(cache) } catch { log("label cache not written: \(error.localizedDescription)") }
            } else {
                perform(output)
            }
        }
        guard changed, canSave else { return }
        do {
            try file.save(state.settings, apps: state.apps)
            if storageError?.hasPrefix("Settings could not be saved") == true { storageError = nil }
        } catch {
            storageError = "Settings could not be saved to \(file.url.path): \(error.localizedDescription)"
            log(storageError!)
        }
    }

    func known(_ type: DeviceType) -> KnownDeviceType? {
        state.known(type)
    }
}
