import Combine
import Foundation
import TelekinCore

/// Holds the app state, runs every event through the core reducer, hands the
/// outputs to the shell and saves the settings when they change.
final class Store: ObservableObject {
    @Published private(set) var state: AppState
    /// Shown on top of Settings: the settings file could not be read or saved.
    @Published private(set) var storageError: String?

    /// A row the list should show the user (layers.follow_row): select it,
    /// scroll to it, highlight it, and for a new row focus "Choose Action".
    /// The Core decides (`Output.followRow`); the token makes the same row count again.
    struct Follow: Equatable {
        let rowID: UUID
        let focusAction: Bool
        let token = UUID()
    }
    @Published private(set) var follow: Follow?

    /// Fires when a closed Settings window is opened again, so the view can apply the
    /// initial selection anew; rebuilding the view for that costs ~0.4 s.
    let settingsReopened = PassthroughSubject<Void, Never>()

    private let file: SettingsFile
    /// What a gamepad's device described last: a cache, lost without a message when it can't be read or written.
    private let labelCache: LabelCacheFile
    var perform: (Output) -> Void = { _ in }

    init(file: SettingsFile, labelCache: LabelCacheFile, ownBundleID: String?) {
        self.file = file
        self.labelCache = labelCache
        let loaded = file.load()
        state = AppState(settings: loaded.devices, apps: loaded.apps, rememberedLabels: labelCache.load(),
                         ownBundleID: ownBundleID)
        storageError = loaded.error
        if let error = loaded.error { log(error) }
    }

    /// For previews: a fixed state, saved nowhere useful.
    init(previewing state: AppState) {
        file = SettingsFile(url: FileManager.default.temporaryDirectory.appendingPathComponent("telekin-preview.json"))
        labelCache = LabelCacheFile(url: FileManager.default.temporaryDirectory.appendingPathComponent("telekin-preview-labels.json"))
        self.state = state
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
        guard changed else { return }
        do {
            try file.save(state.settings, apps: state.apps)
        } catch {
            storageError = "Settings could not be saved to \(file.url.path): \(error.localizedDescription)"
            log(storageError!)
        }
    }

    func known(_ type: DeviceType) -> KnownDeviceType? {
        state.known(type)
    }
}
