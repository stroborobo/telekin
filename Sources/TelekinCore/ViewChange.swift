import Foundation

/// Whether the Settings views must hear of the change from `old` to `new` (R9). Live input (held inputs, tap
/// candidates, running mappings, the recogniser's chain) is not view state: the pages show none of it, and an event
/// that changes only that must not re-render them (measured on 1.4.2: 16–23 % CPU with Settings open, ~2 % closed).
/// A running input recording shows live input, so while one runs, or ends, every change counts.
public func viewsHear(of old: AppState, _ new: AppState) -> Bool {
    if old.recording != nil || new.recording != nil { return old != new }
    return withoutLiveInput(old) != withoutLiveInput(new)
}

private func withoutLiveInput(_ state: AppState) -> AppState {
    var copy = state
    copy.running = []
    copy.recogniser = ChainRecogniser()
    for index in copy.devices.indices {
        copy.devices[index].runtime.held = []
        copy.devices[index].runtime.taps = [:]
    }
    return copy
}
