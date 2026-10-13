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

    private let file: SettingsFile
    var perform: (Output) -> Void = { _ in }

    init(file: SettingsFile) {
        self.file = file
        let loaded = file.load()
        state = AppState(devices: loaded.devices)
        storageError = loaded.error
        if let error = loaded.error { log(error) }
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
        state = next
        if next.recording == nil { addedForRecording = nil }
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
        guard known.connected else { return }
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
        send(.cancelInputRecording(.button))
        addedForRecording = nil
    }

    func known(_ type: DeviceType) -> KnownDeviceType? {
        state.devices.first { $0.deviceType == type }
    }
}
