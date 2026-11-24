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

@Test func theFreeStickAndADirectionOfTheSameStickAreNoDuplicates() {
    func row(_ input: Input, _ effect: Effect) -> Mapping {
        Mapping(id: UUID(), enabled: true, modifiers: [], input: input, action: Action(effect: effect, keys: nil))
    }
    let free = row(GamepadLayout.freeStick(.left), .mouseMove)
    let sameStick = row(GamepadLayout.stickInput(.left, .up), .missionControl)
    let otherStick = row(GamepadLayout.stickInput(.right, .up), .missionControl)
    let settings = DeviceSettings(deviceType: pad, deadZonePercent: 15, mappings: [free, sameStick, otherStick])
    #expect(settings.chainMeaning(of: free, scope: free.forApp).duplicates.isEmpty)
    #expect(settings.chainMeaning(of: sameStick, scope: nil).duplicates.isEmpty)
    #expect(settings.chainMeaning(of: otherStick, scope: nil).duplicates.isEmpty)
}

@Test func theStickModeOfAGamepadCannotBeSet() {
    let state = AppState(settings: [DeviceSettings(deviceType: pad, deadZonePercent: 15)])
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
    let left = GamepadLayout.stickInput(.left, .up)
    #expect(try JSONDecoder().decode(Input.self, from: encoder.encode(left)) == left)
}

@Test func aGamepadMappingSurvivesTheSettingsFile() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("telekin-\(UUID()).json")
    defer { try? FileManager.default.removeItem(at: url) }
    let settings = DeviceSettings(deviceType: pad, deadZonePercent: 20, mappings: [
        Mapping(id: UUID(), enabled: true, modifiers: [.button("Left Shoulder")],
                input: GamepadLayout.freeStick(.right),
                action: Action(effect: .scroll, keys: nil))])
    let file = SettingsFile(url: url)
    try file.save([settings])
    let loaded = file.load()
    #expect(loaded.error == nil)
    #expect(loaded.devices.map(\.deviceType) == [pad])
    #expect(loaded.devices == [settings])
}

@Test func labelsFollowTheDeviceAndFallBackToTheKey() {
    let labels = InputLabels(["Button A": InputLabel(name: "A Button", symbol: "a.circle")])
    #expect(label(of: .button("Button A"), on: pad, labels).name == "A Button")
    #expect(label(of: .button("Button A"), on: pad, labels).symbol == "a.circle")
    #expect(label(of: .button("Button Y"), on: pad, labels).name == "Button Y")
    #expect(label(of: GamepadLayout.freeStick(.left), on: pad, labels).name == "Left Stick")
    #expect(label(of: GamepadLayout.freeStick(.right), on: pad, labels).name == "Right Stick")
    #expect(label(of: .press(.joyCon), on: DeviceType(name: "Joy-Con (R)")).name == "Stick Press")
}

/// How a known device type of `type` with these labels shows `input`.
private func label(of input: Input, on type: DeviceType, _ labels: InputLabels = InputLabels()) -> InputLabel {
    var runtime = DeviceRuntime(deviceType: type)
    runtime.labels = labels
    return runtime.label(of: input)
}

private func symbol(of input: Input, on type: DeviceType, _ labels: InputLabels = InputLabels()) -> String? {
    label(of: input, on: type, labels).symbol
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

private func record(_ steps: [(Bool, Input)]) -> (modifiers: Set<Modifier>, input: Input)? {
    var recogniser = ChainRecogniser()
    var result: (modifiers: Set<Modifier>, input: Input)?
    for (down, input) in steps {
        if down { recogniser.pressed(input) } else if let chain = recogniser.released(input) { result = chain }
    }
    return result
}

@Test func aGamepadStickMovedOneWayRecordsThatSticksDirection() {
    let up = GamepadLayout.stickInput(.left, .up)
    let chain = record([(true, up), (true, GamepadLayout.freeStick(.left)), (false, GamepadLayout.freeStick(.left)), (false, up)])
    #expect(chain?.input == up)
    #expect(chain?.modifiers == [])
}

@Test func aGamepadStickMovedSeveralWaysRecordsItsFreeStick() {
    let up = GamepadLayout.stickInput(.left, .up), side = GamepadLayout.stickInput(.left, .left)
    let chain = record([(true, up), (false, up), (true, side), (false, side)])
    #expect(chain?.input == GamepadLayout.freeStick(.left))
}

@Test func theTwoSticksOfAGamepadDontMerge() {
    let l = GamepadLayout.stickInput(.left, .up), r = GamepadLayout.stickInput(.right, .down)
    let chain = record([(true, l), (true, r), (false, l), (false, r)])
    #expect(chain?.modifiers == [], "a stick input before the last one is left out")
    #expect(chain?.input == r)
}

@Test func aFreeGamepadStickBeforeTheLastInputIsLeftOutAndWarned() {
    var recogniser = ChainRecogniser()
    let a = GamepadLayout.stickInput(.left, .up), b = GamepadLayout.stickInput(.left, .down)
    recogniser.pressed(a); recogniser.pressed(b); recogniser.pressed(.button("Button A"))
    #expect(recogniser.dropsStick)
    #expect(recogniser.chainSoFar == [GamepadLayout.freeStick(.left), .button("Button A")])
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
    #expect(GamepadLayout.freeStick(.right).asModifier == nil)
    #expect(GamepadLayout.freeStick(.left).asModifier == nil)
    #expect(GamepadLayout.stickInput(.right, .up).asModifier == .direction(.up, .right))
}

// MARK: chip symbols

@Test func aJoyConInputHasASymbolOfItsSide() {
    let right = DeviceType(name: "Joy-Con (R)"), leftType = DeviceType(name: "Joy-Con (L)")
    #expect(symbol(of: .button("ZR"), on: right) == "zr.rectangle.roundedtop")
    #expect(symbol(of: .button("A"), on: right) == "a.circle")
    #expect(symbol(of: .button("−"), on: leftType) == "minus.circle")
    #expect(symbol(of: .freeStick, on: right) == "r.joystick")
    #expect(symbol(of: .freeStick, on: leftType) == "l.joystick")
    #expect(symbol(of: .press(.joyCon), on: leftType) == "l.joystick.press.down")
    #expect(symbol(of: .stick(.up), on: right) == "r.joystick.tilt.up")
    #expect(symbol(of: .stick(.left), on: leftType) == "l.joystick.tilt.left")
}

@Test func anInputWithoutASymbolHasNone() {
    #expect(symbol(of: .button("Capture"), on: DeviceType(name: "Joy-Con (R)")) == "camera.circle")
    #expect(symbol(of: .button("Button Z"), on: pad) == nil)
}

@Test func aGamepadSymbolComesFromTheDevice() {
    let labels = InputLabels(["Left Shoulder": InputLabel(name: "Left Bumper", symbol: "lb.rectangle.roundedbottom")])
    #expect(symbol(of: .button("Left Shoulder"), on: pad, labels) == "lb.rectangle.roundedbottom")
    #expect(symbol(of: GamepadLayout.freeStick(.right), on: pad) == "r.joystick")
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

// MARK: the stick reader at its exact boundaries

@Test func aMagnitudeEqualToTheDeadZoneIsStillNeutral() {
    #expect(StickReading.read(x: 0.5, y: 0, deadZonePercent: 50, held: nil) == .neutral)
    #expect(StickReading.read(x: 0, y: -0.5, deadZonePercent: 50, held: nil) == .neutral)
    // The first value above it presses, with a vector that has only just left zero.
    let above = StickReading.read(x: 0.5.nextUp, y: 0, deadZonePercent: 50, held: nil)
    #expect(above.direction == .right)
    #expect(above.free)
    #expect(above.vector.x > 0 && above.vector.x < 1e-12)
}

@Test func aHeldStickAtTheDeadZoneKeepsItsDirectionWithAZeroVector() {
    #expect(StickReading.read(x: 0.5, y: 0, deadZonePercent: 50, held: .right)
            == StickReading(direction: .right, vector: .zero))
}

@Test func aHeldStickIsReleasedAtTheReleaseThresholdAndNotAboveIt() {
    let threshold = 0.5 - StickReading.releaseBand
    #expect(StickReading.read(x: threshold, y: 0, deadZonePercent: 50, held: .right) == .neutral)
    #expect(StickReading.read(x: threshold.nextUp, y: 0, deadZonePercent: 50, held: .right)
            == StickReading(direction: .right, vector: .zero))
    #expect(StickReading.read(x: threshold.nextUp, y: 0, deadZonePercent: 50, held: nil) == .neutral,
            "a stick that wasn't pressed needs the whole dead zone")
}

@Test func theReleaseThresholdNeverGoesBelowZero() {
    #expect(StickReading.read(x: 0.001, y: 0, deadZonePercent: 3, held: .right).direction == .right)
    #expect(StickReading.read(x: 0, y: 0, deadZonePercent: 3, held: .right) == .neutral)
}

@Test func anAxisExactly25PercentStrongerDoesNotSwitchTheHeldDirection() {
    let held = 0.4
    let exactly = held * StickReading.switchRatio
    #expect(StickReading.switchRatio == 1.25)
    #expect(StickReading.read(x: held, y: exactly, deadZonePercent: 15, held: .right).direction == .right)
    #expect(StickReading.read(x: held, y: exactly.nextUp, deadZonePercent: 15, held: .right).direction == .up)
    #expect(StickReading.read(x: exactly, y: held, deadZonePercent: 15, held: .up).direction == .up)
    #expect(StickReading.read(x: exactly.nextUp, y: held, deadZonePercent: 15, held: .up).direction == .right)
    #expect(StickReading.read(x: -exactly.nextUp, y: held, deadZonePercent: 15, held: .up).direction == .left)
    #expect(StickReading.read(x: held, y: -exactly.nextUp, deadZonePercent: 15, held: .right).direction == .down)
}

@Test func theExactDiagonalPicksTheVerticalDirectionUnlessAnotherIsHeld() {
    #expect(StickReading.read(x: 0.5, y: 0.5, deadZonePercent: 15, held: nil).direction == .up)
    #expect(StickReading.read(x: -0.5, y: 0.5, deadZonePercent: 15, held: nil).direction == .up)
    #expect(StickReading.read(x: 0.5, y: -0.5, deadZonePercent: 15, held: nil).direction == .down)
    #expect(StickReading.read(x: -0.5, y: -0.5, deadZonePercent: 15, held: nil).direction == .down)
    #expect(StickReading.read(x: 0.5, y: 0.5, deadZonePercent: 15, held: .right).direction == .right)
    #expect(StickReading.read(x: 0.5, y: 0.5, deadZonePercent: 15, held: .up).direction == .up)
    #expect(StickReading.read(x: -0.5, y: -0.5, deadZonePercent: 15, held: .left).direction == .left)
    #expect(StickReading.read(x: -0.5, y: -0.5, deadZonePercent: 15, held: .down).direction == .down)
}

@Test func aHeldDirectionThatPointsTheOtherWayDoesNotHoldOnToTheStick() {
    #expect(StickReading.read(x: -0.5, y: 0.5, deadZonePercent: 15, held: .right).direction == .up)
}
