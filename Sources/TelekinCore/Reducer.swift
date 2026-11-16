import Foundation

/// What happens to Telekin: from the system (devices, inputs) or the user.
public enum Event: Equatable, Sendable {
    case deviceConnected(DeviceType)
    case deviceDisconnected(DeviceType)
    /// A percentage (a Joy-Con's five levels are 0, 25, 50, 75 and 100; the first full
    /// report after a connect doesn't count, see `ModeMachine.readsBattery`).
    case batteryRead(DeviceType, level: Int)
    /// A connected device says what it calls its inputs (a gamepad: GameController's names and symbols by element key).
    case inputsDescribed(DeviceType, InputLabels)
    case inputPressed(DeviceType, Input)
    case inputReleased(DeviceType, Input)
    case addMapping(DeviceType, id: UUID)
    case setMappingEnabled(UUID, Bool)
    case removeMapping(UUID)
    case setChain(UUID, modifiers: Set<Modifier>, input: Input?)
    case assignAction(UUID, Action?)
    case quit
    case appStarted(firstStart: Bool, granted: Bool)
    case permissionChecked(granted: Bool)
    case setDeadZone(DeviceType, Int)
    case setStickMode(DeviceType, StickMode)
    case removeDeviceType(DeviceType)
    case setOpenAtLogin(Bool)
    case startInputRecording(UUID)
    case cancelInputRecording(CancelReason)
    /// Time passes: lets an input recording time out.
    case tick
}

/// What the app shell has to do after an event.
public enum Output: Equatable, Sendable {
    /// Key down, mouse button down, or the start of a mouse/scroll stream.
    case actionStarted(Mapping)
    /// Key up, mouse button up, or the end of a stream.
    case actionEnded(Mapping)
    /// A short press, down and up at once.
    case actionTapped(Mapping)
    /// Show Settings, with the explanation how to grant "send events".
    case openSettings(permissionPrompt: Bool)
    /// Show the connection overlay (it closes by itself after `Config.overlayDuration`).
    case showConnectionOverlay(name: String, level: Int, low: Bool, delay: TimeInterval)
}

/// The spec's rules as one pure function. A rule whose `requires` fail leaves
/// the state unchanged and has no outputs.
public func reduce(_ state: AppState, _ event: Event, now: Date, config: Config = .standard) -> (AppState, [Output]) {
    var next = state
    var outputs: [Output] = []

    switch event {
    case let .deviceConnected(type):
        if let index = next.devices.firstIndex(where: { $0.deviceType == type }) {
            next.devices[index].runtime.connectedCount += 1
            next.devices[index].runtime.batteryLevel = nil
        } else {
            var known = KnownDeviceType(detected: type)
            known.runtime.connectedCount = 1
            next.devices.append(known)
        }

    case let .batteryRead(type, level):
        guard let index = next.devices.firstIndex(where: { $0.deviceType == type }),
              next.devices[index].connected, next.devices[index].runtime.batteryLevel != level else { break }
        let previous = next.devices[index].runtime.batteryLevel
        next.devices[index].runtime.batteryLevel = level
        // After a connect macOS shows its own pill first, so ours waits; a drop has no system pill.
        // While connected: once on crossing the low mark, once more at 0 (not on every percent below).
        let low = config.batteryLowPercent
        let delay: TimeInterval? = previous == nil ? config.overlayConnectDelay
            : (level < previous! && level <= low && (previous! > low || level == 0) ? 0 : nil)
        if let delay {
            outputs.append(.showConnectionOverlay(name: type.name, level: level, low: level <= low, delay: delay))
        }

    case let .inputsDescribed(type, labels):
        guard let index = next.devices.firstIndex(where: { $0.deviceType == type }) else { break }
        next.devices[index].runtime.labels = labels

    case let .deviceDisconnected(type):
        guard let index = next.devices.firstIndex(where: { $0.deviceType == type }),
              next.devices[index].runtime.connectedCount > 0 else { break }
        next.devices[index].runtime.connectedCount -= 1
        if next.devices[index].runtime.connectedCount == 0 {
            next.endRecording(.cancelled(.deviceDisconnected), if: { $0.deviceType == type })
            outputs += endRunning(&next) { owner, _ in owner == type }
            next.devices[index].runtime.held = []
            next.devices[index].runtime.taps = [:]
            if !next.devices[index].configured { next.devices.remove(at: index) }
        }

    case let .inputPressed(type, input) where next.recording?.deviceType == type:
        next.recogniser.pressed(input)

    case let .inputReleased(type, input) where next.recording?.deviceType == type:
        if let recording = next.recording, let chain = next.recogniser.released(input) {
            next.updateMapping(recording.mappingID) {
                $0.modifiers = chain.modifiers
                $0.input = chain.input
            }
            next.endRecording(.completed)
        }

    case let .inputPressed(type, input):
        guard let index = next.devices.firstIndex(where: { $0.deviceType == type }) else { break }
        var runtime = next.devices[index].runtime
        guard runtime.connected, !runtime.held.contains(input) else { break }
        let active = next.activeMappings(of: type)
        let modifiers = next.modifierInputs(of: type)
        let modsBefore = runtime.held.intersection(modifiers)
        runtime.held.insert(input)
        for key in runtime.taps.keys { runtime.taps[key]?.interrupted = true }
        if modifiers.contains(input) {
            runtime.taps[input] = TapCandidate(modifiersAtPress: modsBefore, pressedAt: now, interrupted: false)
        } else {
            for row in active where row.input == input && row.modifierInputs == modsBefore {
                next.running.insert(row.id)
                outputs.append(.actionStarted(row))
            }
        }
        next.devices[index].runtime = runtime

    case let .inputReleased(type, input):
        guard let index = next.devices.firstIndex(where: { $0.deviceType == type }),
              next.devices[index].runtime.held.contains(input) else { break }
        next.devices[index].runtime.held.remove(input)
        outputs += endRunning(&next) { owner, row in owner == type && row.chain.contains(input) }
        if let tap = next.devices[index].runtime.taps.removeValue(forKey: input),
           !tap.interrupted, now.timeIntervalSince(tap.pressedAt) < config.tapDuration {
            // A tap can't stream, so continuous rows ignore it.
            for row in next.activeMappings(of: type)
            where row.input == input && row.modifierInputs == tap.modifiersAtPress && row.action?.kind == .trigger {
                outputs.append(.actionTapped(row))
            }
        }

    case let .addMapping(type, id):
        guard let index = next.devices.firstIndex(where: { $0.deviceType == type }) else { break }
        var settings = next.devices[index].settings ?? DeviceSettings(deviceType: type, deadZonePercent: config.defaultDeadZonePercent)
        settings.mappings.append(Mapping(id: id, enabled: true, modifiers: [], input: nil, action: nil))
        next.devices[index].settings = settings

    case let .setMappingEnabled(id, enabled):
        guard next.recording == nil else { break }
        next.updateMapping(id) { $0.enabled = enabled }

    case let .removeMapping(id):
        guard next.recording == nil else { break }
        for index in next.devices.indices { next.devices[index].settings?.mappings.removeAll { $0.id == id } }

    case let .setChain(id, modifiers, input):
        guard next.recording == nil else { break }
        outputs += endRunning(&next) { _, row in row.id == id }
        next.updateMapping(id) {
            $0.modifiers = modifiers
            $0.input = input
        }

    case let .assignAction(id, action):
        guard next.recording == nil else { break }
        outputs += endRunning(&next) { _, row in row.id == id }
        next.updateMapping(id) { $0.action = action }

    case .quit:
        outputs += endRunning(&next) { _, _ in true }

    case let .appStarted(firstStart, granted):
        next.permissionGranted = granted
        if firstStart || !granted { outputs.append(.openSettings(permissionPrompt: !granted)) }

    case let .permissionChecked(granted):
        next.permissionGranted = granted

    case let .setDeadZone(type, percent):
        guard (0...config.maxDeadZonePercent).contains(percent),
              let index = next.devices.firstIndex(where: { $0.deviceType == type && $0.configured }) else { break }
        next.devices[index].settings?.deadZonePercent = percent

    case let .setStickMode(type, mode):
        guard type.family == .joyCon,
              let index = next.devices.firstIndex(where: { $0.deviceType == type && $0.configured }) else { break }
        next.devices[index].settings?.stickMode = mode

    case let .removeDeviceType(type):
        guard next.recording == nil,
              let index = next.devices.firstIndex(where: { $0.deviceType == type && $0.configured }) else { break }
        next.devices[index].settings = nil
        if !next.devices[index].connected { next.devices.remove(at: index) }

    case let .setOpenAtLogin(enabled):
        next.openAtLogin = enabled

    case let .startInputRecording(id):
        guard next.recording == nil,
              let index = next.devices.firstIndex(where: { $0.mappings.contains { $0.id == id } }),
              next.devices[index].connected else { break }
        let type = next.devices[index].deviceType
        next.recording = InputRecording(mappingID: id, deviceType: type, startedAt: now)
        next.recogniser = ChainRecogniser()
        outputs += endRunning(&next) { owner, _ in owner == type }
        next.devices[index].runtime.held = []
        next.devices[index].runtime.taps = [:]

    case let .cancelInputRecording(reason):
        next.endRecording(.cancelled(reason))

    case .tick:
        if let recording = next.recording, now.timeIntervalSince(recording.startedAt) >= config.recordingTimeout {
            next.endRecording(.cancelled(.timeout))
        }
    }

    // MappingStopsBeingActive: whatever made a mapping inactive (or removed
    // it) also ends its running action.
    for known in state.devices {
        let applying = Set(next.activeMappings(of: known.deviceType).map(\.id))
        for row in known.mappings where next.running.contains(row.id) && !applying.contains(row.id) {
            next.running.remove(row.id)
            outputs.append(.actionEnded(row))
        }
    }

    return (next, outputs)
}

extension AppState {
    /// Ends the running input recording (if it passes `matches`) and records how.
    mutating func endRecording(_ outcome: RecordingEnd.Outcome, if matches: (InputRecording) -> Bool = { _ in true }) {
        guard let recording, matches(recording) else { return }
        lastRecordingEnd = RecordingEnd(mappingID: recording.mappingID, outcome: outcome)
        self.recording = nil
    }

    mutating func updateMapping(_ id: UUID, _ change: (inout Mapping) -> Void) {
        for d in devices.indices {
            if let m = devices[d].settings?.mappings.firstIndex(where: { $0.id == id }) { change(&devices[d].settings!.mappings[m]) }
        }
    }
}

/// Ends every running action whose mapping matches, in Settings order.
private func endRunning(_ state: inout AppState, where matches: (DeviceType, Mapping) -> Bool) -> [Output] {
    var outputs: [Output] = []
    for known in state.devices {
        for row in known.mappings where state.running.contains(row.id) && matches(known.deviceType, row) {
            state.running.remove(row.id)
            outputs.append(.actionEnded(row))
        }
    }
    return outputs
}
