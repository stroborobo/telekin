import Foundation
import Testing
@testable import TelekinCore

private let pad = DeviceType(name: "Xbox One", family: .gamepad)

/// A state with a configured Joy-Con (R) whose dead zone and stick mode are given, and the given other types.
private func state(deadZone: Int = 25, stickMode: StickMode = .precise, others: [KnownDeviceType] = [],
                   rows: [Mapping] = []) -> AppState {
    var known = KnownDeviceType(settings: DeviceSettings(deviceType: joyConR, deadZonePercent: deadZone,
                                                         stickMode: stickMode, mappings: rows))
    known.runtime.connectedCount = 1
    return AppState(devices: [known] + others)
}

// MARK: the dead zone that applies now

@Test func aTypeUsesItsOwnDeadZone() {
    #expect(state(deadZone: 25).deadZonePercent(for: joyConR) == 25)
    #expect(state(deadZone: 0).deadZonePercent(for: joyConR) == 0)
}

@Test func aTypeWithoutSettingsUsesTheDefaultDeadZone() {
    #expect(state().deadZonePercent(for: pad) == Config.standard.defaultDeadZonePercent)
    var detected = KnownDeviceType(detected: pad)
    detected.runtime.connectedCount = 1
    #expect(state(others: [detected]).deadZonePercent(for: pad) == 15)
}

@Test func whileAnInputRecordingOfTheTypeRunsTheDeadZoneIsTheRecordingsOwn() {
    let row = mapping([], nil, key("F12"))
    let running = recording([row])
    #expect(running.deadZonePercent(for: joyConR) == Config.standard.recordingDeadZone(15))
    #expect(running.deadZonePercent(for: joyConR) == 50)
    // A larger dead zone than the recording's stays.
    var wide = connected([row])
    wide.devices[0].settings?.deadZonePercent = 70
    let (wideRunning, _) = reduce(wide, .startInputRecording(row.id), now: t0)
    #expect(wideRunning.deadZonePercent(for: joyConR) == 70)
}

@Test func anInputRecordingOfAnotherTypeLeavesTheDeadZoneAlone() {
    let row = mapping([], nil, key("F12"))
    var detected = KnownDeviceType(detected: pad)
    detected.runtime.connectedCount = 1
    let (running, _) = reduce(state(deadZone: 25, others: [detected], rows: [row]), .startInputRecording(row.id), now: t0)
    #expect(running.recording?.deviceType == joyConR)
    #expect(running.deadZonePercent(for: joyConR) == 50)
    #expect(running.deadZonePercent(for: pad) == 15)
}

@Test func theDeadZoneIsItsOwnAgainWhenTheInputRecordingEnds() {
    let row = mapping([], nil, key("F12"))
    let (running, _) = reduce(connected([row]), .startInputRecording(row.id), now: t0)
    let (done, _) = reduce(running, .cancelInputRecording(.button), now: t0 + 1)
    #expect(done.recording == nil)
    #expect(done.deadZonePercent(for: joyConR) == 15)
}

// MARK: the stick mode that applies

@Test func aTypeUsesItsOwnStickModeAndPreciseWithoutSettings() {
    #expect(state(stickMode: .simple).stickMode(for: joyConR) == .simple)
    #expect(state(stickMode: .precise).stickMode(for: joyConR) == .precise)
    #expect(state().stickMode(for: pad) == .precise)
    var detected = KnownDeviceType(detected: pad)
    detected.runtime.connectedCount = 1
    #expect(state(stickMode: .simple, others: [detected]).stickMode(for: pad) == .precise)
}

// MARK: which stick position an action reads

private let padLeftFree = mapping([], .free(.left), Action(effect: .mouseMove, keys: nil))
private let joyConFree = mapping([], .free(.joyCon), Action(effect: .mouseMove, keys: nil))
private let padRightFree = mapping([], .free(.right), Action(effect: .scroll, keys: nil))

private func twoTypes() -> AppState {
    var gamepad = KnownDeviceType(settings: DeviceSettings(deviceType: pad, deadZonePercent: 15,
                                                           mappings: [padLeftFree, padRightFree]))
    gamepad.runtime.connectedCount = 1
    return state(others: [gamepad], rows: [joyConFree])
}

@Test func anActionReadsTheStickItsInputNamesOnTheTypeThatOwnsTheMapping() {
    let state = twoTypes()
    #expect(state.stickRead(by: joyConFree.id)?.type == joyConR)
    #expect(state.stickRead(by: joyConFree.id)?.stickID == "")
    #expect(state.stickRead(by: padLeftFree.id)?.type == pad)
    #expect(state.stickRead(by: padLeftFree.id)?.stickID == GamepadLayout.leftStick)
    #expect(state.stickRead(by: padRightFree.id)?.stickID == GamepadLayout.rightStick)
    #expect(state.stickRead(by: UUID()) == nil)
}

@Test func aMappingWithoutAStickInputReadsTheJoyConStickKey() {
    // What the shell did: `input?.movedStick?.id ?? DeviceEvent.joyConStickID`.
    let button = mapping([], .button("A"), key("F5"))
    let withButton = state(rows: [button])
    #expect(withButton.stickRead(by: button.id)?.stickID == DeviceEvent.joyConStickID)
    let noInput = mapping([], nil, key("F5"))
    #expect(state(rows: [noInput]).stickRead(by: noInput.id)?.stickID == DeviceEvent.joyConStickID)
}

// MARK: the latest stick positions

@Test func aStickEventIsRememberedByTypeAndStick() {
    var positions = StickPositions()
    positions.record(.stick(joyConR, id: DeviceEvent.joyConStickID, StickVector(x: 0.5, y: -0.25)))
    positions.record(.stick(pad, id: GamepadLayout.leftStick, StickVector(x: 1, y: 0)))
    positions.record(.stick(pad, id: GamepadLayout.rightStick, StickVector(x: 0, y: 1)))
    #expect(positions.position(of: joyConR, stickID: "") == StickVector(x: 0.5, y: -0.25))
    #expect(positions.position(of: pad, stickID: GamepadLayout.leftStick) == StickVector(x: 1, y: 0))
    #expect(positions.position(of: pad, stickID: GamepadLayout.rightStick) == StickVector(x: 0, y: 1))
}

@Test func theLatestPositionReplacesTheEarlierOneAndAnUnknownStickIsAtRest() {
    var positions = StickPositions()
    #expect(positions.position(of: pad, stickID: GamepadLayout.leftStick) == .zero)
    positions.record(.stick(pad, id: GamepadLayout.leftStick, StickVector(x: 1, y: 0)))
    positions.record(.stick(pad, id: GamepadLayout.leftStick, StickVector(x: -1, y: 0.5)))
    #expect(positions.position(of: pad, stickID: GamepadLayout.leftStick) == StickVector(x: -1, y: 0.5))
    #expect(positions.position(of: joyConR, stickID: "") == .zero)
}

@Test func onlyStickEventsChangeThePositions() {
    var positions = StickPositions()
    positions.record(.pressed(joyConR, .button("A")))
    positions.record(.connected(pad))
    positions.record(.batteryRead(joyConR, level: 50))
    #expect(positions == StickPositions())
}

@Test func anActionReadsTheLatestPositionOfItsOwnersStick() {
    let state = twoTypes()
    var positions = StickPositions()
    positions.record(.stick(joyConR, id: "", StickVector(x: 0.1, y: 0.2)))
    positions.record(.stick(pad, id: GamepadLayout.leftStick, StickVector(x: 0.3, y: 0.4)))
    positions.record(.stick(pad, id: GamepadLayout.rightStick, StickVector(x: 0.5, y: 0.6)))
    #expect(positions.read(by: joyConFree.id, in: state) == StickVector(x: 0.1, y: 0.2))
    #expect(positions.read(by: padLeftFree.id, in: state) == StickVector(x: 0.3, y: 0.4))
    #expect(positions.read(by: padRightFree.id, in: state) == StickVector(x: 0.5, y: 0.6))
    #expect(positions.read(by: UUID(), in: state) == .zero)
}

@Test func theSameStickKeyOnAnotherTypeIsNotMixedUp() {
    let state = twoTypes()
    var positions = StickPositions()
    positions.record(.stick(joyConR, id: GamepadLayout.leftStick, StickVector(x: 9, y: 9)))
    #expect(positions.read(by: padLeftFree.id, in: state) == .zero)
}
