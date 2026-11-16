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
    #expect(StickReading.read(x: 0.1, y: 0.1, deadZonePercent: 15, held: nil) == .neutral)
}

@Test func aGamepadStickOutsideTheDeadZoneGivesTheStrongerAxisAndAScaledVector() {
    let up = StickReading.read(x: 0.1, y: 0.9, deadZonePercent: 10, held: nil)
    #expect(up.direction == .up)
    #expect(up.free)
    #expect(up.vector.y > 0.8 && up.vector.x > 0)
    #expect(StickReading.read(x: -0.9, y: 0.1, deadZonePercent: 10, held: nil).direction == .left)
}

@Test func aHeldGamepadStickReleasesOnlyAbitInsideTheDeadZone() {
    #expect(StickReading.read(x: 0, y: 0.13, deadZonePercent: 15, held: nil) == .neutral)
    #expect(StickReading.read(x: 0, y: 0.13, deadZonePercent: 15, held: .up).direction == .up)
    #expect(StickReading.read(x: 0, y: 0.09, deadZonePercent: 15, held: .up) == .neutral)
}

@Test func aHeldDirectionIsKeptNearTheDiagonal() {
    #expect(StickReading.read(x: 0.7, y: 0.8, deadZonePercent: 15, held: .right).direction == .right)
    #expect(StickReading.read(x: 0.3, y: 0.9, deadZonePercent: 15, held: .right).direction == .up)
}

// MARK: input recording on a gamepad

private let leftID = GamepadLayout.leftStick
private let rightID = GamepadLayout.rightStick

private func record(_ steps: [(Bool, Input)]) -> (modifiers: Set<Input>, input: Input)? {
    var recogniser = ChainRecogniser()
    var result: (modifiers: Set<Input>, input: Input)?
    for (down, input) in steps {
        if down { recogniser.pressed(input) } else if let chain = recogniser.released(input) { result = chain }
    }
    return result
}

@Test func aGamepadStickMovedOneWayRecordsThatSticksDirection() {
    let up = GamepadLayout.stickInput(leftID, .up)
    let chain = record([(true, up), (true, GamepadLayout.freeStick(leftID)), (false, GamepadLayout.freeStick(leftID)), (false, up)])
    #expect(chain?.input == up)
    #expect(chain?.modifiers == [])
}

@Test func aGamepadStickMovedSeveralWaysRecordsItsFreeStick() {
    let up = GamepadLayout.stickInput(leftID, .up), side = GamepadLayout.stickInput(leftID, .left)
    let chain = record([(true, up), (false, up), (true, side), (false, side)])
    #expect(chain?.input == GamepadLayout.freeStick(leftID))
}

@Test func theTwoSticksOfAGamepadDontMerge() {
    let l = GamepadLayout.stickInput(leftID, .up), r = GamepadLayout.stickInput(rightID, .down)
    let chain = record([(true, l), (true, r), (false, l), (false, r)])
    #expect(chain?.modifiers == [l])
    #expect(chain?.input == r)
}

@Test func aFreeGamepadStickBeforeTheLastInputIsLeftOutAndWarned() {
    var recogniser = ChainRecogniser()
    let a = GamepadLayout.stickInput(leftID, .up), b = GamepadLayout.stickInput(leftID, .down)
    recogniser.pressed(a); recogniser.pressed(b); recogniser.pressed(.button("Button A"))
    #expect(recogniser.dropsFreeStick)
    #expect(recogniser.chainSoFar == [GamepadLayout.freeStick(leftID), .button("Button A")])
    _ = recogniser.released(a); _ = recogniser.released(b)
    let chain = recogniser.released(.button("Button A"))
    #expect(chain?.modifiers == [])
    #expect(chain?.input == .button("Button A"))
}

@Test func aJoyConStickIsRecordedAsBefore() {
    let chain = record([(true, .stick(.up)), (false, .stick(.up))])
    #expect(chain?.input == .stick(.up))
    #expect(record([(true, .stick(.up)), (false, .stick(.up)), (true, .stick(.left)), (false, .stick(.left))])?.input == .freeStick)
}

@Test func noFreeStickOfAGamepadIsAModifier() {
    let modifier = GamepadLayout.freeStick(rightID)
    var known = KnownDeviceType(deviceType: pad, deadZonePercent: 15)
    known.configured = true
    let id = UUID()
    known.mappings = [Mapping(id: id, enabled: true, modifiers: [], input: nil, action: nil)]
    let state = AppState(devices: [known])
    #expect(reduce(state, .setChain(id, modifiers: [modifier], input: .button("Button A")), now: t0).0 == state)
}

// MARK: chip symbols

@Test func aJoyConInputHasASymbolOfItsSide() {
    let right = DeviceType(name: "Joy-Con (R)"), leftType = DeviceType(name: "Joy-Con (L)")
    #expect(symbol(of: .button("ZR"), on: right) == "zr.rectangle.roundedtop")
    #expect(symbol(of: .button("A"), on: right) == "a.circle")
    #expect(symbol(of: .button("−"), on: leftType) == "minus.circle")
    #expect(symbol(of: .freeStick, on: right) == "r.joystick")
    #expect(symbol(of: .freeStick, on: leftType) == "l.joystick")
    #expect(symbol(of: .button("Stick press"), on: leftType) == "l.joystick.press.down")
    #expect(symbol(of: .stick(.up), on: right) == "r.joystick.tilt.up")
    #expect(symbol(of: .stick(.left), on: leftType) == "l.joystick.tilt.left")
}

@Test func anInputWithoutASymbolHasNone() {
    #expect(symbol(of: .button("Capture"), on: DeviceType(name: "Joy-Con (R)")) == "camera.circle")
    #expect(symbol(of: .button("Button Z"), on: pad) == nil)
}

@Test func aGamepadSymbolComesFromTheDevice() {
    DeviceLabels.shared.register(["Left Shoulder": InputLabel(name: "Left Bumper", symbol: "lb.rectangle.roundedbottom")])
    #expect(symbol(of: .button("Left Shoulder"), on: pad) == "lb.rectangle.roundedbottom")
    #expect(symbol(of: GamepadLayout.freeStick(GamepadLayout.rightStick), on: pad) == "r.joystick")
}

@Test func theLeftJoyConArrowButtonsHaveDpadSymbols() {
    let leftType = DeviceType(name: "Joy-Con (L)")
    #expect(["Up", "Down", "Left", "Right"].map { symbol(of: .button($0), on: leftType) }
            == ["dpad.up.fill", "dpad.down.fill", "dpad.left.fill", "dpad.right.fill"])
}

@Test func slAndSrHaveNoSymbolAndShowAsText() {
    for side in ["Joy-Con (L)", "Joy-Con (R)"] {
        #expect(symbol(of: .button("SL"), on: DeviceType(name: side)) == nil)
        #expect(symbol(of: .button("SR"), on: DeviceType(name: side)) == nil)
    }
}
