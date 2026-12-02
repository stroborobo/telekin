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
    /// What GameController's generic extended gamepad calls its inputs, at app start: shown by a gamepad type that
    /// isn't connected and has no remembered description.
    case genericLabelsDescribed(InputLabels)
    case inputPressed(DeviceType, Input)
    case inputReleased(DeviceType, Input)
    /// Adds an empty mapping; with `forApp`, one for that known app.
    case addMapping(DeviceType, id: UUID, forApp: String? = nil)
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
    /// What the user wants for "Open at Login"; the shell asks macOS and reports back (`openAtLoginReported`).
    case openAtLoginWanted(Bool)
    /// What macOS says about the login item.
    case openAtLoginReported(Bool)
    /// "Grant Access…" was chosen.
    case grantAccessRequested
    /// "+" (the toolbar, the empty page): adds a mapping to the device type; when the type is connected, its input
    /// recording starts at once and remembers that "+" started it.
    case plusPressed(DeviceType, id: UUID, forApp: String? = nil)
    case startInputRecording(UUID)
    case cancelInputRecording(CancelReason)
    /// "Set Manually" in the input recording a "+" started: stops it and keeps the empty row.
    case setRecordingManually
    /// The shell reports that the time asked for by `startRecordingTimeout` has passed.
    case recordingTimedOut(RecordingID)
    /// macOS names another app as frontmost (its bundle identifier; nil for an app without one).
    case frontAppChanged(String?)
    /// An app chosen from the running ones gets mappings of its own.
    /// `isGame`: the app declares a games category; it reads the controller itself, so it starts without the general
    /// mappings (`SetIncludeGeneral` switches them on).
    case addKnownApp(bundleID: String, name: String, isGame: Bool)
    /// An app leaves out the general mappings and extra modifiers on one device type, or takes them in again; it
    /// replaces that type's earlier choice for the app. Sets the type up when it only is detected, so the choice is stored.
    case setIncludeGeneral(DeviceType, bundleID: String, include: Bool)
    /// Removes the app and its mappings on every device type.
    case removeKnownApp(String)
    /// Moves a mapping to an app, or back to the general ones (nil). `replace` removes the target's mappings on the
    /// same chain first; without it both stay (duplicates).
    case moveMapping(UUID, to: String?, replace: Bool)
    /// Copies a mapping to an app, or to the general ones (nil), as a new mapping with `newID`; `replace` as in move.
    case copyMapping(UUID, to: String?, replace: Bool, newID: UUID)
    /// Copies a mapping in the same place as a new mapping with `newID`, switched off (DuplicateMapping): it fires
    /// together with nothing, so nothing is asked.
    case duplicateMapping(UUID, newID: UUID)
    /// Declares a button a modifier for the device type, in general (nil) or for a known app; sets the type up.
    case addExtraModifier(DeviceType, forApp: String?, Modifier)
    case removeExtraModifier(DeviceType, forApp: String?, Modifier)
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
    /// Settings shows a row (`layers.follow_row`): select it, scroll to it, highlight it; with `focusAction`, "Choose
    /// Action" gets the focus. Once per output, so the same row counts again.
    case followRow(UUID, focusAction: Bool)
    /// Report `recordingTimedOut` for this recording once `after` seconds have passed.
    case startRecordingTimeout(RecordingID, after: TimeInterval)
    /// The stick mode of this device type changed (the state already holds the new one): switch its connected
    /// Joy-Cons to the report mode that fits.
    case stickModeChanged(DeviceType)
    /// Register or remove the login item, then report what macOS says (`openAtLoginReported`).
    case setLoginItem(enabled: Bool)
    /// Put Telekin into the Accessibility list and open that pane.
    case openAccessibilitySettings
    /// Write this as the cache file's content: what each gamepad device type's device described last.
    case rememberLabels([DeviceType: InputLabels])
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
        // Joy-Cons have fixed symbols and no entry.
        if type.family == .gamepad, next.rememberedLabels[type] != labels {
            next.rememberedLabels[type] = labels
            outputs.append(.rememberLabels(next.rememberedLabels))
        }

    case let .genericLabelsDescribed(labels):
        for index in next.devices.indices {
            let known = next.devices[index]
            if known.deviceType.family == .gamepad, !known.connected, next.rememberedLabels[known.deviceType] == nil {
                next.devices[index].runtime.labels = labels
            }
        }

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
            outputs.append(.followRow(recording.mappingID, focusAction: recording.startedFromAdd))
        }

    case let .inputPressed(type, input):
        guard let index = next.devices.firstIndex(where: { $0.deviceType == type }) else { break }
        var runtime = next.devices[index].runtime
        guard runtime.connected, !runtime.held.contains(input) else { break }
        let active = next.applyingMappings(of: type)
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
            for row in next.applyingMappings(of: type)
            where row.input == input && row.modifierInputs == tap.modifiersAtPress && row.action?.kind == .trigger {
                outputs.append(.actionTapped(row))
            }
        }

    case let .addMapping(type, id, app):
        next.addMapping(type, id, forApp: app, defaultDeadZone: config.defaultDeadZonePercent)

    case let .plusPressed(type, id, app):
        guard next.addMapping(type, id, forApp: app, defaultDeadZone: config.defaultDeadZonePercent) else { break }
        if next.known(type)?.connected == true {
            outputs += next.startRecording(id, fromAdd: true, now: now, config: config)
        } else {
            outputs.append(.followRow(id, focusAction: true))
        }

    case let .setMappingEnabled(id, enabled):
        guard next.recording == nil else { break }
        next.updateMapping(id) { $0.enabled = enabled }

    case let .removeMapping(id):
        guard next.recording == nil else { break }
        next.removeMapping(id)

    case let .setChain(id, modifiers, input):
        guard next.recording == nil, !modifiers.contains(where: \.isStickInput) else { break }
        outputs += endRunning(&next) { _, row in row.id == id }
        let moves = next.mapping(id).map { $0.modifiers != modifiers } ?? false
        next.updateMapping(id) {
            $0.modifiers = modifiers
            $0.input = input
        }
        // Another modifier set is another layer: the list shows the row where it went.
        if moves { outputs.append(.followRow(id, focusAction: false)) }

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
              let index = next.devices.firstIndex(where: { $0.deviceType == type && $0.configured }),
              next.devices[index].settings?.stickMode != mode else { break }
        next.devices[index].settings?.stickMode = mode
        outputs.append(.stickModeChanged(type))

    case let .removeDeviceType(type):
        guard next.recording == nil,
              let index = next.devices.firstIndex(where: { $0.deviceType == type && $0.configured }) else { break }
        // Without settings the type is read as precise again: a connected Joy-Con has to follow.
        if next.devices[index].settings?.stickMode != .precise { outputs.append(.stickModeChanged(type)) }
        next.devices[index].settings = nil
        if !next.devices[index].connected { next.devices.remove(at: index) }

    case let .openAtLoginWanted(enabled):
        outputs.append(.setLoginItem(enabled: enabled))

    case let .openAtLoginReported(enabled):
        next.openAtLogin = enabled

    case .grantAccessRequested:
        outputs.append(.openAccessibilitySettings)

    case let .startInputRecording(id):
        outputs += next.startRecording(id, fromAdd: false, now: now, config: config)

    case let .cancelInputRecording(reason):
        guard let recording = next.recording else { break }
        next.endRecording(.cancelled(reason))
        // Esc and Cancel take the row a "+" added with them; a timeout and a disconnect keep it (they never come here).
        if recording.startedFromAdd { next.removeMapping(recording.mappingID) }

    case .setRecordingManually:
        guard let recording = next.recording, recording.startedFromAdd else { break }
        next.endRecording(.cancelled(.button))
        outputs.append(.followRow(recording.mappingID, focusAction: true))

    case let .recordingTimedOut(id):
        // Named by identity, never by time: the report of an earlier recording of the same row changes nothing.
        guard next.recording?.id == id else { break }
        next.endRecording(.cancelled(.timeout))

    case let .frontAppChanged(bundleID):
        next.frontAppID = bundleID
        // A tap that began before the change doesn't count; what stops applying ends below.
        for d in next.devices.indices {
            for key in next.devices[d].runtime.taps.keys { next.devices[d].runtime.taps[key]?.interrupted = true }
        }

    case let .addKnownApp(bundleID, name, isGame):
        guard bundleID != next.ownBundleID, !next.apps.contains(where: { $0.bundleID == bundleID }) else { break }
        next.apps.append(KnownApp(bundleID: bundleID, name: name, includeGeneralDefault: !isGame))

    case let .setIncludeGeneral(type, bundleID, include):
        guard next.recording == nil, next.apps.contains(where: { $0.bundleID == bundleID }),
              let index = next.devices.firstIndex(where: { $0.deviceType == type }) else { break }
        var settings = next.devices[index].settings ?? DeviceSettings(deviceType: type, deadZonePercent: config.defaultDeadZonePercent)
        settings.generalChoices.removeAll { $0.app == bundleID }
        settings.generalChoices.append(GeneralChoice(app: bundleID, include: include))
        next.devices[index].settings = settings

    case let .removeKnownApp(bundleID):
        guard next.recording == nil, next.apps.contains(where: { $0.bundleID == bundleID }) else { break }
        for d in next.devices.indices {
            next.devices[d].settings?.mappings.removeAll { $0.forApp == bundleID }
            next.devices[d].settings?.extraModifiers.removeAll { $0.forApp == bundleID }
            next.devices[d].settings?.generalChoices.removeAll { $0.app == bundleID }
        }
        next.apps.removeAll { $0.bundleID == bundleID }

    case let .addExtraModifier(type, app, modifier):
        let extra = ExtraModifier(forApp: app, modifier)
        guard next.recording == nil, !modifier.isStickInput, let index = next.devices.firstIndex(where: { $0.deviceType == type }),
              app.map({ app in next.apps.contains { $0.bundleID == app } }) ?? true,
              next.devices[index].settings?.extraModifiers.contains(extra) != true else { break }
        var settings = next.devices[index].settings ?? DeviceSettings(deviceType: type, deadZonePercent: config.defaultDeadZonePercent)
        settings.extraModifiers.append(extra)
        next.devices[index].settings = settings

    case let .removeExtraModifier(type, app, modifier):
        guard next.recording == nil, let index = next.devices.firstIndex(where: { $0.deviceType == type }) else { break }
        next.devices[index].settings?.extraModifiers.removeAll { $0 == ExtraModifier(forApp: app, modifier) }

    case let .moveMapping(id, target, replace):
        guard let row = next.placeable(id, to: target) else { break }
        if replace { next.removeConflicts(of: row, at: target) }
        next.updateMapping(id) { $0.forApp = target }

    case let .copyMapping(id, target, replace, newID):
        guard next.mapping(newID) == nil, let row = next.placeable(id, to: target),
              let d = next.devices.firstIndex(where: { $0.mappings.contains { $0.id == id } }) else { break }
        if replace { next.removeConflicts(of: row, at: target) }
        next.devices[d].settings?.mappings.append(Mapping(id: newID, enabled: row.enabled, modifiers: row.modifiers,
                                                          input: row.input, action: row.action, forApp: target))
        outputs.append(.followRow(newID, focusAction: false))

    case let .duplicateMapping(id, newID):
        guard next.recording == nil, next.mapping(newID) == nil, let row = next.mapping(id),
              let d = next.devices.firstIndex(where: { $0.mappings.contains { $0.id == id } }) else { break }
        next.devices[d].settings?.mappings.append(Mapping(id: newID, enabled: false, modifiers: row.modifiers,
                                                          input: row.input, action: row.action, forApp: row.forApp))
        outputs.append(.followRow(newID, focusAction: false))
    }

    // MappingStopsApplying: whatever made a mapping stop applying (disabled, removed, moved, replaced, another app
    // in front) also ends its running action.
    for known in state.devices {
        let applying = Set(next.applyingMappings(of: known.deviceType).map(\.id))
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

    /// Adds an empty, enabled mapping to a listed device type (a detected one becomes configured, with the defaults),
    /// general or for a known app. False when the type isn't listed or the app isn't known.
    @discardableResult
    mutating func addMapping(_ type: DeviceType, _ id: UUID, forApp app: String?, defaultDeadZone: Int) -> Bool {
        guard let index = devices.firstIndex(where: { $0.deviceType == type }),
              app.map({ app in apps.contains { $0.bundleID == app } }) ?? true else { return false }
        var settings = devices[index].settings ?? DeviceSettings(deviceType: type, deadZonePercent: defaultDeadZone)
        settings.mappings.append(Mapping(id: id, enabled: true, modifiers: [], input: nil, action: nil, forApp: app))
        devices[index].settings = settings
        return true
    }

    /// The mapping a move or copy takes, if it may: no recording runs, the target is the general mappings or a
    /// known app, and it isn't where the mapping already is.
    func placeable(_ id: UUID, to target: String?) -> Mapping? {
        guard recording == nil, let row = mapping(id), row.forApp != target,
              target.map({ target in apps.contains { $0.bundleID == target } }) ?? true else { return nil }
        return row
    }

    /// Removes the target's mappings with the same chain as `row` (`replace` of a move or copy).
    mutating func removeConflicts(of row: Mapping, at target: String?) {
        for d in devices.indices {
            guard let settings = devices[d].settings, settings.mappings.contains(where: { $0.id == row.id }) else { continue }
            let gone = Set(settings.chainMeaning(of: row, scope: target).conflicts.map(\.id))
            devices[d].settings?.mappings.removeAll { gone.contains($0.id) }
        }
    }

    mutating func removeMapping(_ id: UUID) {
        for index in devices.indices { devices[index].settings?.mappings.removeAll { $0.id == id } }
    }

    /// Starts the input recording of a mapping of a connected device type, unless one is running: the type's
    /// running actions and held inputs end, and the shell is asked for the timeout.
    mutating func startRecording(_ id: UUID, fromAdd: Bool, now: Date, config: Config) -> [Output] {
        guard recording == nil,
              let index = devices.firstIndex(where: { $0.mappings.contains { $0.id == id } }),
              devices[index].connected else { return [] }
        let type = devices[index].deviceType
        recordingsStarted += 1
        let recordingID = RecordingID(number: recordingsStarted)
        recording = InputRecording(id: recordingID, mappingID: id, deviceType: type, startedAt: now, startedFromAdd: fromAdd)
        recogniser = ChainRecogniser()
        var outputs = endRunning(&self) { owner, _ in owner == type }
        devices[index].runtime.held = []
        devices[index].runtime.taps = [:]
        outputs.append(.startRecordingTimeout(recordingID, after: config.recordingTimeout))
        return outputs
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
