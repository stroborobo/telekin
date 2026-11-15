import Foundation
import Testing
@testable import TelekinCore

private let pad = DeviceType(name: "Xbox One", family: .gamepad)

@Test func gamepadInputsAreListedInDisplayOrderWithTwoSticks() {
    let names = inputs(of: pad).map(\.name)
    #expect(names.first == "Left Shoulder")
    #expect(names.firstIndex(of: "Button A")! < names.firstIndex(of: "Direction Pad Up")!)
    #expect(names.firstIndex(of: "Direction Pad Down")! < names.firstIndex(of: "Button Menu")!)
    #expect(names.firstIndex(of: "Left Thumbstick")! < names.firstIndex(of: "Right Thumbstick Button")!)
    #expect(names.last == "Right Thumbstick")
    #expect(Set(names).count == names.count)
}

@Test func aJoyConKeepsItsInputsAndAnUnknownTypeHasNone() {
    #expect(inputs(of: DeviceType(name: "Joy-Con (R)")).contains(.freeStick))
    #expect(inputs(of: DeviceType(name: "Something")).isEmpty)
}

@Test func theFreeStickOfOneStickDuplicatesOnlyThatSticksDirections() {
    var known = KnownDeviceType(deviceType: pad, deadZonePercent: 15)
    known.configured = true
    func row(_ input: Input, _ effect: Effect) -> Mapping {
        Mapping(id: UUID(), enabled: true, modifiers: [], input: input, action: Action(effect: effect, keys: nil))
    }
    let free = row(GamepadLayout.freeStick(GamepadLayout.leftStick), .mouseMove)
    let sameStick = row(GamepadLayout.stickInput(GamepadLayout.leftStick, .up), .missionControl)
    let otherStick = row(GamepadLayout.stickInput(GamepadLayout.rightStick, .up), .missionControl)
    known.mappings = [free, sameStick, otherStick]
    #expect(known.duplicates(of: free).map(\.id) == [sameStick.id])
}

@Test func theStickModeOfAGamepadCannotBeSet() {
    var known = KnownDeviceType(deviceType: pad, deadZonePercent: 15)
    known.configured = true
    let state = AppState(devices: [known])
    #expect(reduce(state, .setStickMode(pad, .simple), now: t0).0 == state)
}

@Test func theFamilyIsStoredOnlyForGamepads() throws {
    let encoder = JSONEncoder()
    #expect(try String(data: encoder.encode(DeviceType(name: "Joy-Con (R)")), encoding: .utf8) == #"{"name":"Joy-Con (R)"}"#)
    let stored = try encoder.encode(pad)
    #expect(try JSONDecoder().decode(DeviceType.self, from: stored) == pad)
    #expect(try JSONDecoder().decode(DeviceType.self, from: Data(#"{"name":"Joy-Con (L)"}"#.utf8)).family == .joyCon)
}

@Test func aStickInputStoresItsStickOnlyWhenItHasOne() throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    #expect(try String(data: encoder.encode(Input.freeStick), encoding: .utf8) == #"{"name":"Stick","stick":"free"}"#)
    let left = GamepadLayout.stickInput(GamepadLayout.leftStick, .up)
    #expect(try JSONDecoder().decode(Input.self, from: encoder.encode(left)) == left)
}

@Test func aGamepadMappingSurvivesTheSettingsFile() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("telekin-\(UUID()).json")
    defer { try? FileManager.default.removeItem(at: url) }
    var known = KnownDeviceType(deviceType: pad, deadZonePercent: 20)
    known.configured = true
    known.mappings = [Mapping(id: UUID(), enabled: true, modifiers: [.button("Left Shoulder")],
                              input: GamepadLayout.freeStick(GamepadLayout.rightStick),
                              action: Action(effect: .scroll, keys: nil))]
    let file = SettingsFile(url: url)
    try file.save(AppState(devices: [known]))
    let loaded = file.load()
    #expect(loaded.error == nil)
    #expect(loaded.devices.map(\.deviceType) == [pad])
    #expect(loaded.devices[0].mappings == known.mappings)
}

@Test func labelsFollowTheDeviceAndFallBackToTheKey() {
    DeviceLabels.shared.register(["Button A": InputLabel(name: "A Button", symbol: "a.circle")])
    #expect(Input.button("Button A").displayName == "A Button")
    #expect(DeviceLabels.shared.symbol(forDisplayName: "A Button") == "a.circle")
    #expect(Input.button("Button Y").displayName == "Button Y")
    #expect(GamepadLayout.freeStick(GamepadLayout.leftStick).displayName == "Left Stick")
    #expect(GamepadLayout.freeStick(GamepadLayout.rightStick).displayName == "Right Stick")
    #expect(Input.button("Stick press").displayName == "Stick Press")
}

// MARK: stick

@Test func aGamepadStickInsideTheDeadZoneIsNeutral() {
    #expect(GamepadStick.read(x: 0.1, y: 0.1, deadZonePercent: 15, held: nil) == .neutral)
}

@Test func aGamepadStickOutsideTheDeadZoneGivesTheStrongerAxisAndAScaledVector() {
    let up = GamepadStick.read(x: 0.1, y: 0.9, deadZonePercent: 10, held: nil)
    #expect(up.direction == .up)
    #expect(up.free)
    #expect(up.vector.y > 0.8 && up.vector.x > 0)
    #expect(GamepadStick.read(x: -0.9, y: 0.1, deadZonePercent: 10, held: nil).direction == .left)
}

@Test func aHeldGamepadStickReleasesOnlyAbitInsideTheDeadZone() {
    #expect(GamepadStick.read(x: 0, y: 0.13, deadZonePercent: 15, held: nil) == .neutral)
    #expect(GamepadStick.read(x: 0, y: 0.13, deadZonePercent: 15, held: .up).direction == .up)
    #expect(GamepadStick.read(x: 0, y: 0.09, deadZonePercent: 15, held: .up) == .neutral)
}

@Test func aHeldDirectionIsKeptNearTheDiagonal() {
    #expect(GamepadStick.read(x: 0.7, y: 0.8, deadZonePercent: 15, held: .right).direction == .right)
    #expect(GamepadStick.read(x: 0.3, y: 0.9, deadZonePercent: 15, held: .right).direction == .up)
}
