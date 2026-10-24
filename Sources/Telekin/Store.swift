import Combine
import Foundation
import TelekinCore

/// Holds the app state, runs every event through the core reducer, hands the
/// outputs to the shell and saves the settings when they change.
final class Store: ObservableObject {
    @Published private(set) var state: AppState
    /// Shown on top of Settings: the settings file could not be read or saved.
    @Published private(set) var storageError: String?

    /// The mapping that "+" just created for an input recording: cancelling
    /// removes it again, "Set Manually" keeps it.
    private(set) var addedForRecording: UUID?

    /// A row the list should show the user (layers.follow_row): select it,
    /// scroll to it, highlight it, and for a new row focus "Choose Action".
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
    var perform: (Output) -> Void = { _ in }

    init(file: SettingsFile) {
        self.file = file
        let loaded = file.load()
        state = AppState(devices: loaded.devices)
        storageError = loaded.error
        if let error = loaded.error { log(error) }
    }

    /// For previews: a fixed state, saved nowhere useful.
    init(previewing state: AppState) {
        file = SettingsFile(url: FileManager.default.temporaryDirectory.appendingPathComponent("telekin-preview.json"))
        self.state = state
    }

    func send(_ event: Event) {
        let (next, outputs) = reduce(state, event, now: Date())
        if case .startInputRecording = event, let started = next.recording {
            // Let the input recording time out; a tick after it ended changes nothing.
            DispatchQueue.main.asyncAfter(deadline: .now() + Config.standard.recordingTimeout + 0.05) { [weak self] in
                if self?.state.recording == started { self?.send(.tick) }
            }
        }
        let changed = next.persistentDevices != state.persistentDevices
        let movedRow = movedLayer(by: event)
        let completed = next.lastRecordingEnd != state.lastRecordingEnd ? next.lastRecordingEnd : nil
        let wasAdded = addedForRecording
        state = next
        if next.recording == nil { addedForRecording = nil }
        if let completed, completed.outcome == .completed {
            follow = Follow(rowID: completed.mappingID, focusAction: wasAdded == completed.mappingID)
        } else if let movedRow {
            follow = Follow(rowID: movedRow, focusAction: false)
        }
        outputs.forEach(perform)
        guard changed else { return }
        do {
            try file.save(state)
        } catch {
            storageError = "Settings could not be saved to \(file.url.path): \(error.localizedDescription)"
            log(storageError!)
        }
    }

    /// "+": adds a mapping; with the controller connected, its chain is
    /// recorded right away, otherwise the empty row just appears.
    func addMapping(to known: KnownDeviceType) {
        let id = UUID()
        send(.addMapping(known.deviceType, id: id))
        guard known.connected else {
            follow = Follow(rowID: id, focusAction: true)
            return
        }
        send(.startInputRecording(id))
        addedForRecording = state.recording?.mappingID == id ? id : nil
    }

    /// Cancels the running input recording; one that "+" started also takes
    /// its new, empty row with it.
    func cancelRecording(_ reason: CancelReason) {
        guard let recording = state.recording else { return }
        send(.cancelInputRecording(reason))
        if addedForRecording == recording.mappingID { send(.removeMapping(recording.mappingID)) }
        addedForRecording = nil
    }

    /// "Set Manually": stops recording and keeps the empty row.
    func setManually() {
        let id = state.recording?.mappingID
        send(.cancelInputRecording(.button))
        addedForRecording = nil
        follow = id.map { Follow(rowID: $0, focusAction: true) }
    }

    /// The row a chain change moves into another layer, if `event` is one.
    private func movedLayer(by event: Event) -> UUID? {
        guard case let .setChain(id, modifiers, _) = event, let row = state.mapping(id), row.modifiers != modifiers
        else { return nil }
        return id
    }

    func known(_ type: DeviceType) -> KnownDeviceType? {
        state.devices.first { $0.deviceType == type }
    }
}
