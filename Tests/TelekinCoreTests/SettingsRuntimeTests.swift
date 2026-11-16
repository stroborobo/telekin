import Foundation
import Testing
@testable import TelekinCore

// Settings (what the file stores) and runtime (what is true now) are two values per device type: a runtime
// change never touches the settings value, and every setting change does.

private func state(_ rows: [Mapping] = [zrA, zrAlone]) -> AppState { connected(rows) }

private func settingsAfter(_ events: [Event], from start: AppState) -> [DeviceSettings] {
    run(start, events.map { ($0, t0) }).0.settings
}

@Test func aRuntimeChangeLeavesTheSettingsValueEqual() {
    let start = state()
    let before = start.settings
    let labels = InputLabels(["ZR": InputLabel(name: "Zed", symbol: nil)])
    let runtimeEvents: [[Event]] = [
        [.deviceConnected(joyConR)],
        [.deviceConnected(joyConR), .deviceDisconnected(joyConR)],
        [press("ZR")],
        [press("ZR"), release("ZR")],
        [press("A"), release("A"), press("ZR")],
        [.batteryRead(joyConR, level: 50)],
        [.batteryRead(joyConR, level: 50), .batteryRead(joyConR, level: 25)],
        [.inputsDescribed(joyConR, labels)],
        [press("ZR"), .deviceDisconnected(joyConR)],
        [.startInputRecording(zrA.id)],
        [.startInputRecording(zrA.id), .cancelInputRecording(.button)],
    ]
    for events in runtimeEvents {
        #expect(settingsAfter(events, from: start) == before, "\(events)")
    }
}

@Test func aRuntimeChangeChangesTheRuntimeAndNotTheSettingsOfThatType() {
    let (next, _) = run(state(), [(press("ZR"), t0), (.batteryRead(joyConR, level: 50), t0)])
    #expect(next.devices[0].runtime.held == [.button("ZR")])
    #expect(next.devices[0].runtime.batteryLevel == 50)
    #expect(next.devices[0].settings == state().devices[0].settings)
}

@Test func everySettingChangeChangesTheSettingsValue() {
    let start = state()
    let extra = mapping([], .button("B"), key("F1"))
    let settingEvents: [(String, Event)] = [
        ("dead zone", .setDeadZone(joyConR, 30)),
        ("stick mode", .setStickMode(joyConR, .simple)),
        ("add mapping", .addMapping(joyConR, id: extra.id)),
        ("remove mapping", .removeMapping(zrA.id)),
        ("disable", .setMappingEnabled(zrA.id, false)),
        ("chain", .setChain(zrA.id, modifiers: [], input: .button("B"))),
        ("action", .assignAction(zrA.id, key("F6"))),
        ("remove device type", .removeDeviceType(joyConR)),
    ]
    for (name, event) in settingEvents {
        let (next, _) = reduce(start, event, now: t0)
        #expect(next.settings != start.settings, "\(name) changes the settings")
    }
}

@Test func aSettingChangeLeavesTheRuntimeAlone() {
    var start = state()
    start.devices[0].runtime.batteryLevel = 75
    let before = start.devices[0].runtime
    for event: Event in [.setDeadZone(joyConR, 30), .setStickMode(joyConR, .simple), .setMappingEnabled(zrA.id, false)] {
        #expect(reduce(start, event, now: t0).0.devices[0].runtime == before)
    }
}

@Test func aDetectedTypeHasRuntimeAndNoSettings() {
    let (detected, _) = reduce(AppState(), .deviceConnected(joyConR), now: t0)
    #expect(detected.devices[0].settings == nil)
    #expect(detected.devices[0].runtime.connected)
    #expect(detected.settings.isEmpty)
    // The first mapping makes it configured, with the default dead zone and precise sticks.
    let (configured, _) = reduce(detected, .addMapping(joyConR, id: UUID()), now: t0)
    #expect(configured.settings.map(\.deadZonePercent) == [Config.standard.defaultDeadZonePercent])
    #expect(configured.settings.map(\.stickMode) == [.precise])
    #expect(configured.devices[0].runtime == detected.devices[0].runtime)
}

@Test func theSettingsValueListsTheConfiguredTypesInListOrder() {
    let left = DeviceType(name: "Joy-Con (L)")
    var app = AppState(settings: [DeviceSettings(deviceType: left, deadZonePercent: 20),
                                  DeviceSettings(deviceType: joyConR, deadZonePercent: 25)])
    app = reduce(app, .deviceConnected(DeviceType(name: "Xbox One", family: .gamepad)), now: t0).0
    #expect(app.devices.map(\.deviceType.name) == ["Joy-Con (L)", "Joy-Con (R)", "Xbox One"])
    #expect(app.settings.map(\.deviceType) == [left, joyConR])
    #expect(app.settings.map(\.deadZonePercent) == [20, 25])
}

@Test func removingAConnectedTypeDropsItsSettingsAndKeepsItsRuntime() {
    let (next, _) = reduce(state(), .removeDeviceType(joyConR), now: t0)
    #expect(next.settings.isEmpty)
    #expect(next.devices[0].settings == nil)
    #expect(next.devices[0].runtime.connected)
}

// MARK: the one function that says which mappings apply now

@Test func theMappingsThatApplyAreTheEnabledCompleteAndValidOnes() {
    let enabled = mapping([], .button("A"), key("F1"))
    let disabled = mapping([], .button("B"), key("F2"), enabled: false)
    let incomplete = mapping([], .button("X"), nil)
    let blank = mapping([], nil, nil)
    let invalid = mapping([], .button("Y"), Action(effect: .mouseMove, keys: nil))
    let freeStickTrigger = mapping([], .freeStick, key("F3"))
    let app = state([enabled, disabled, incomplete, blank, invalid, freeStickTrigger])
    #expect(app.applyingMappings(of: joyConR).map(\.id) == [enabled.id])
}

@Test func theActiveMappingsFollowTheSettingsOfThatTypeOnly() {
    let left = DeviceType(name: "Joy-Con (L)")
    let rowR = mapping([], .button("A"), key("F1"))
    let rowL = mapping([], .button("B"), key("F2"))
    let app = AppState(settings: [DeviceSettings(deviceType: joyConR, deadZonePercent: 15, mappings: [rowR]),
                                  DeviceSettings(deviceType: left, deadZonePercent: 15, mappings: [rowL])])
    #expect(app.applyingMappings(of: joyConR).map(\.id) == [rowR.id])
    #expect(app.applyingMappings(of: left).map(\.id) == [rowL.id])
    #expect(app.applyingMappings(of: DeviceType(name: "Unknown")).isEmpty)
    let (detected, _) = reduce(AppState(), .deviceConnected(joyConR), now: t0)
    #expect(detected.applyingMappings(of: joyConR).isEmpty)
}

@Test func aRowStopsApplyingTheMomentItIsDisabledIncompleteOrInvalid() {
    let row = mapping([], .button("A"), key("F1"))
    let start = state([row])
    #expect(start.applyingMappings(of: joyConR).map(\.id) == [row.id])
    #expect(reduce(start, .setMappingEnabled(row.id, false), now: t0).0.applyingMappings(of: joyConR).isEmpty)
    #expect(reduce(start, .setChain(row.id, modifiers: [], input: nil), now: t0).0.applyingMappings(of: joyConR).isEmpty)
    #expect(reduce(start, .assignAction(row.id, Action(effect: .mouseMove, keys: nil)), now: t0).0
        .applyingMappings(of: joyConR).isEmpty)
}

@Test func theModifierInputsAndHeldModifiersComeFromTheMappingsThatApply() {
    let off = mapping([.button("R")], .button("A"), key("F9"), enabled: false)
    let app = state([zrA, zrAlone, off])
    #expect(app.modifierInputs(of: joyConR) == [.button("ZR")], "only ZR is a modifier of a row that applies")
    let (holding, _) = reduce(app, press("ZR"), now: t0)
    #expect(holding.heldModifiers(of: joyConR) == [.button("ZR")])
    let (alsoA, _) = reduce(holding, press("A"), now: t0)
    #expect(alsoA.heldModifiers(of: joyConR) == [.button("ZR")], "a button that is no modifier is not held as one")
    #expect(app.heldModifiers(of: joyConR).isEmpty)
    #expect(app.modifierInputs(of: DeviceType(name: "Unknown")).isEmpty)
}

@Test func whatAnActionRunsOnFollowsTheSameFunction() {
    // Disabling the row a press started ends its action (MappingStopsBeingActive), through the same question.
    let a = mapping([], .button("A"), key("F12"))
    let (state, outputs) = run(connected([a]), [(press("A"), t0), (.setMappingEnabled(a.id, false), t0 + 1)])
    #expect(outputs == [.actionStarted(a), .actionEnded(a)])
    #expect(state.running.isEmpty)
}

@Test func theTapAndModifierHintsReadTheActiveRowsOnly() {
    let off = mapping([.button("ZR")], .button("B"), key("F9"), enabled: false)
    let rows = [off, zrAlone]
    let active = state(rows).known(joyConR)!.settings!
    #expect(!active.tapOnly(zrAlone), "a disabled modifier row makes nothing tap-only")
    #expect(active.chainsUsingAsModifier(.button("ZR"), seenBy: zrAlone).isEmpty)
    let on = state([zrA, zrAlone]).known(joyConR)!.settings!
    #expect(on.tapOnly(zrAlone))
    #expect(on.chainsUsingAsModifier(.button("ZR"), seenBy: zrAlone).map(\.id) == [zrA.id])
}
