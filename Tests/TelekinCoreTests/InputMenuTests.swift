import Foundation
import Testing
@testable import TelekinCore

// The input menu as the Core describes it, item for item: what 1.2.4's `Menus.swift` showed for a Joy-Con and
// for a gamepad (titles, order, symbols, the checkmark, what `excluded` and `allowStick` leave out).

private let joyConLeft = DeviceType(name: "Joy-Con (L)")
private let xbox = DeviceType(name: "Xbox One", family: .gamepad)

private func device(_ type: DeviceType, labels: InputLabels = InputLabels()) -> DeviceRuntime {
    var runtime = DeviceRuntime(deviceType: type)
    runtime.labels = labels
    return runtime
}

/// "title [symbol] ✓?" for every item, to compare whole menus at a glance.
private func lines(_ items: [InputMenuItem]) -> [String] {
    items.map { "\($0.title) [\($0.symbol ?? "-")]\($0.selected ? " ✓" : "")" }
}

private func lines(_ stick: InputMenuStick) -> [String] {
    lines(stick.directions) + [stick.free.map { "free: " + lines([$0])[0] } ?? "no free"]
        + [stick.press.map { "press: " + lines([$0])[0] } ?? "no press"]
}

@Test func theRightJoyConsMenuIsItsButtonsAndOneStick() {
    let menu = device(joyConR).inputMenu(current: nil, excluded: [], allowStick: true)
    #expect(lines(menu.buttons) == [
        "ZR [zr.rectangle.roundedtop]", "R [r.rectangle.roundedbottom]", "SL [-]", "SR [-]",
        "X [x.circle]", "Y [y.circle]", "A [a.circle]", "B [b.circle]",
        "+ [plus.circle]", "Home [house.circle]",
    ])
    #expect(menu.sticks.map(\.title) == ["Stick"])
    #expect(lines(menu.sticks[0]) == [
        "Up [r.joystick.tilt.up]", "Left [r.joystick.tilt.left]", "Right [r.joystick.tilt.right]",
        "Down [r.joystick.tilt.down]", "free: Free [r.joystick]", "press: Press [r.joystick.press.down]",
    ])
    #expect(menu.buttons.map(\.input) == JoyConLayout.right.buttons.map(\.input).filter { $0 != .press(.joyCon) })
    #expect(menu.sticks[0].directions.map(\.input) == StickDirection.allCases.map(Input.stick))
    #expect(menu.sticks[0].free?.input == .freeStick)
    #expect(menu.sticks[0].press?.input == .press(.joyCon))
}

@Test func theLeftJoyConsMenuHasItsOwnButtonsAndSymbols() {
    let menu = device(joyConLeft).inputMenu(current: nil, excluded: [], allowStick: true)
    #expect(lines(menu.buttons) == [
        "ZL [zl.rectangle.roundedtop]", "L [l.rectangle.roundedbottom]", "SL [-]", "SR [-]",
        "Up [dpad.up.fill]", "Left [dpad.left.fill]", "Right [dpad.right.fill]", "Down [dpad.down.fill]",
        "− [minus.circle]", "Capture [camera.circle]",
    ])
    #expect(lines(menu.sticks[0]) == [
        "Up [l.joystick.tilt.up]", "Left [l.joystick.tilt.left]", "Right [l.joystick.tilt.right]",
        "Down [l.joystick.tilt.down]", "free: Free [l.joystick]", "press: Press [l.joystick.press.down]",
    ])
}

@Test func withoutAllowStickNoStickMovementIsOffered() {
    let joyCon = device(joyConR).inputMenu(current: nil, excluded: [], allowStick: false)
    #expect(joyCon.sticks[0].free == nil)
    #expect(joyCon.sticks[0].press != nil)
    #expect(joyCon.sticks[0].directions.isEmpty)
    let pad = device(xbox).inputMenu(current: nil, excluded: [], allowStick: false)
    #expect(pad.sticks.map(\.free) == [nil, nil])
    #expect(pad.sticks.allSatisfy { $0.press != nil && $0.directions.isEmpty })
}

@Test func anExcludedInputIsLeftOutExceptTheCurrentOne() {
    let excluded: Set<Input> = [.button("ZR"), .stick(.left), .freeStick, .press(.joyCon)]
    let menu = device(joyConR).inputMenu(current: nil, excluded: excluded, allowStick: true)
    #expect(!menu.buttons.map(\.input).contains(.button("ZR")))
    #expect(menu.buttons.count == 9)
    #expect(menu.sticks[0].directions.map(\.title) == ["Up", "Right", "Down"])
    #expect(menu.sticks[0].free == nil)
    #expect(menu.sticks[0].press == nil)

    let current = device(joyConR).inputMenu(current: .button("ZR"), excluded: excluded, allowStick: true)
    #expect(current.buttons.first?.input == .button("ZR"))
    #expect(current.buttons.first?.selected == true)
    #expect(current.buttons.filter(\.selected).count == 1)
    let freeIsCurrent = device(joyConR).inputMenu(current: .freeStick, excluded: excluded, allowStick: true)
    #expect(freeIsCurrent.sticks[0].free?.selected == true)
}

@Test func aGamepadsMenuHasItsButtonsThenOneSectionPerStick() {
    let labels = InputLabels([
        "Button A": InputLabel(name: "A Button", symbol: "a.circle"),
        "Left Thumbstick Up": InputLabel(name: "Left Thumbstick (Up)", symbol: "arrowtriangle.up"),
        "Right Thumbstick Button": InputLabel(name: "Right Thumbstick Button", symbol: "r.joystick.press.down"),
    ])
    let menu = device(xbox, labels: labels).inputMenu(current: GamepadLayout.stickInput(.right, .down),
                                                      excluded: [], allowStick: true)
    #expect(menu.buttons.map(\.input) == GamepadLayout.buttons)
    #expect(lines(menu.buttons) == [
        "Left Shoulder [-]", "Right Shoulder [-]", "Left Trigger [-]", "Right Trigger [-]",
        "A Button [a.circle]", "Button B [-]", "Button X [-]", "Button Y [-]",
        "Direction Pad Up [-]", "Direction Pad Left [-]", "Direction Pad Right [-]", "Direction Pad Down [-]",
        "Button Menu [-]", "Button Options [-]", "Button Home [-]",
    ])
    #expect(menu.sticks.map(\.title) == ["Left Stick", "Right Stick"])
    #expect(lines(menu.sticks[0]) == [
        "Left Thumbstick (Up) [arrowtriangle.up]", "Left Thumbstick Left [-]", "Left Thumbstick Right [-]",
        "Left Thumbstick Down [-]", "free: Free [l.joystick]", "press: Click [-]",
    ])
    #expect(lines(menu.sticks[1]) == [
        "Right Thumbstick Up [-]", "Right Thumbstick Left [-]", "Right Thumbstick Right [-]",
        "Right Thumbstick Down [-] ✓", "free: Free [r.joystick]", "press: Click [r.joystick.press.down]",
    ])
    #expect(menu.sticks[0].directions.map(\.input) == StickDirection.allCases.map { GamepadLayout.stickInput(.left, $0) })
    #expect(menu.sticks[1].free?.input == GamepadLayout.freeStick(.right))
    #expect(menu.sticks[1].press?.input == GamepadLayout.stickButton(.right))
}

@Test func aGamepadsExcludedInputsAreLeftOutOfItsMenu() {
    let excluded: Set<Input> = [.button("Button A"), GamepadLayout.freeStick(.left), GamepadLayout.stickButton(.right),
                                GamepadLayout.stickInput(.right, .up)]
    let menu = device(xbox).inputMenu(current: nil, excluded: excluded, allowStick: true)
    #expect(menu.buttons.count == 14)
    #expect(!menu.buttons.map(\.input).contains(.button("Button A")))
    #expect(menu.sticks[0].free == nil)
    #expect(menu.sticks[1].free != nil)
    #expect(menu.sticks[1].press == nil)
    #expect(menu.sticks[0].press != nil)
    #expect(menu.sticks[1].directions.count == 3)
}

@Test func aJoyConTypeNobodyKnowsStillOffersItsStick() {
    let menu = device(DeviceType(name: "Something")).inputMenu(current: nil, excluded: [], allowStick: true)
    #expect(menu.buttons.isEmpty)
    #expect(menu.sticks.count == 1)
    #expect(menu.sticks[0].directions.count == 4)
}

@Test func theRecordItemIsOfferedOnlyWhenAskedForAndTheDeviceIsConnected() {
    var connected = device(joyConR)
    connected.connectedCount = 1
    #expect(connected.inputMenu(current: nil, excluded: [], allowStick: true, offersRecord: true).recordTitle == "Record Controller…")
    #expect(connected.inputMenu(current: nil, excluded: [], allowStick: true).recordTitle == nil)
    #expect(device(joyConR).inputMenu(current: nil, excluded: [], allowStick: true, offersRecord: true).recordTitle == nil)
}

@Test func theMenuNamesItsSectionsSoTheViewAddsNoTitle() {
    let menu = device(joyConR).inputMenu(current: nil, excluded: [], allowStick: true)
    #expect(menu.buttonsTitle == "Buttons")
    #expect(menu.sticks.map(\.directionsTitle) == ["Direction"])
}

@Test func theRemoveItemIsOfferedOnlyWhenAskedFor() {
    #expect(device(joyConR).inputMenu(current: .button("A"), excluded: [], allowStick: false, offersRemove: true).removeTitle == "Remove")
    #expect(device(joyConR).inputMenu(current: .button("A"), excluded: [], allowStick: false).removeTitle == nil)
}

// MARK: labels as state

/// A listed device type: configured or only detected, with the labels it has described.
private func known(_ type: DeviceType, configured: Bool = false, labels: InputLabels = InputLabels()) -> KnownDeviceType {
    var known = configured ? KnownDeviceType(settings: DeviceSettings(defaultsFor: type)) : KnownDeviceType(detected: type)
    known.runtime.labels = labels
    return known
}

@Test func aDescribedKeyShowsTheDevicesLabelAndAnUndescribedOneShowsItself() {
    var state = AppState(devices: [known(xbox)])
    state.devices[0].runtime.connectedCount = 1
    let described = InputLabels(["Button A": InputLabel(name: "A Button", symbol: "a.circle")])
    let (next, outputs) = reduce(state, .inputsDescribed(xbox, described), now: t0)
    #expect(outputs == [.rememberLabels([xbox: described])])
    #expect(next.devices[0].runtime.label(of: .button("Button A")) == InputLabel(name: "A Button", symbol: "a.circle"))
    #expect(next.devices[0].runtime.label(of: .button("Button Y")) == InputLabel(name: "Button Y", symbol: nil))
    #expect(next.devices[0].runtime.label(of: GamepadLayout.freeStick(.left)) == InputLabel(name: "Left Stick", symbol: "l.joystick"))
    #expect(next.devices[0].runtime.label(of: GamepadLayout.freeStick(.right)) == InputLabel(name: "Right Stick", symbol: "r.joystick"))
}

@Test func aConfiguredGamepadThatIsNotConnectedShowsItsKeysUntilItConnects() {
    var state = AppState(devices: [known(xbox, configured: true)])
    #expect(state.devices[0].runtime.label(of: .button("Button A")).name == "Button A")
    // A description for a device that isn't listed changes nothing.
    let other = DeviceType(name: "PlayStation", family: .gamepad)
    let described = InputLabels(["Button A": InputLabel(name: "Cross", symbol: "xmark.circle")])
    #expect(reduce(state, .inputsDescribed(other, described), now: t0).0 == state)
    state = reduce(state, .deviceConnected(xbox), now: t0).0
    state = reduce(state, .inputsDescribed(xbox, described), now: t0).0
    #expect(state.devices[0].runtime.label(of: .button("Button A")).name == "Cross")
}

@Test func labelsStayKnownAfterADisconnect() {
    var state = AppState(devices: [known(xbox, configured: true)])
    let described = InputLabels(["Button A": InputLabel(name: "Cross", symbol: "xmark.circle")])
    state = reduce(state, .deviceConnected(xbox), now: t0).0
    state = reduce(state, .inputsDescribed(xbox, described), now: t0).0
    state = reduce(state, .deviceDisconnected(xbox), now: t0).0
    #expect(!state.devices[0].connected)
    #expect(state.devices[0].runtime.label(of: .button("Button A")) == InputLabel(name: "Cross", symbol: "xmark.circle"))
    // Reconnecting keeps them until the device describes itself again.
    state = reduce(state, .deviceConnected(xbox), now: t0).0
    #expect(state.devices[0].runtime.label(of: .button("Button A")).name == "Cross")
}

@Test func twoGamepadTypesKeepTheirOwnLabels() {
    let playStation = DeviceType(name: "PlayStation", family: .gamepad)
    var state = AppState()
    for type in [xbox, playStation] { state = reduce(state, .deviceConnected(type), now: t0).0 }
    state = reduce(state, .inputsDescribed(xbox, InputLabels(["Button A": InputLabel(name: "A Button", symbol: "a.circle")])), now: t0).0
    state = reduce(state, .inputsDescribed(playStation, InputLabels(["Button A": InputLabel(name: "Cross", symbol: "xmark.circle")])), now: t0).0
    let byType = Dictionary(uniqueKeysWithValues: state.devices.map { ($0.deviceType, $0.runtime) })
    #expect(byType[xbox]?.label(of: .button("Button A")) == InputLabel(name: "A Button", symbol: "a.circle"))
    #expect(byType[playStation]?.label(of: .button("Button A")) == InputLabel(name: "Cross", symbol: "xmark.circle"))
    #expect(byType[xbox]?.inputMenu(current: nil, excluded: [], allowStick: true).buttons[4].title == "A Button")
    #expect(byType[playStation]?.inputMenu(current: nil, excluded: [], allowStick: true).buttons[4].title == "Cross")
}

@Test func labelsAreNotWrittenToTheSettingsFile() throws {
    let described = known(xbox, configured: true,
                          labels: InputLabels(["Button A": InputLabel(name: "A Button", symbol: "a.circle")]))
    let url = try temporaryDirectory().appendingPathComponent("settings.json")
    try SettingsFile(url: url).save(AppState(devices: [described]).settings)
    let text = try String(contentsOf: url, encoding: .utf8)
    #expect(!text.contains("A Button"))
    #expect(!text.contains("a.circle"))
    #expect(!text.contains("labels"))
}

@Test func aDeviceEventForTheLabelsIsAReducerEvent() {
    let labels = InputLabels(["Button A": InputLabel(name: "A Button", symbol: "a.circle")])
    #expect(DeviceEvent.described(xbox, labels).reducerEvent == .inputsDescribed(xbox, labels))
}

@Test func theChainOfAMappingIsDescribedWithTheDevicesLabels() {
    let runtime = device(xbox, labels: InputLabels(["Left Shoulder": InputLabel(name: "Left Bumper", symbol: nil)]))
    let row = mapping([.button("Left Shoulder")], GamepadLayout.freeStick(.right), nil)
    #expect(runtime.chainDescription(row) == "Left Bumper + Right Stick")
}

// MARK: drawn names (UI.yaml menus.input_menu: an input without a symbol shows its chip's drawn short name)

private func everyItem(_ menu: InputMenu) -> [InputMenuItem] {
    menu.buttons + menu.sticks.flatMap { $0.directions + [$0.free, $0.press].compactMap { $0 } }
}

@Test func onlyInputsWithoutASymbolAreDrawnAsTheirShortName() {
    for joyCon in [joyConR, joyConLeft] {
        let menu = everyItem(device(joyCon).inputMenu(current: nil, excluded: [], allowStick: true))
        #expect(menu.filter { $0.drawnName != nil }.map(\.title) == ["SL", "SR"])
        #expect(menu.filter { $0.drawnName != nil }.allSatisfy { $0.drawnName == $0.title && $0.symbol == nil })
    }
}

@Test func theDrawnNameFollowsTheChipRuleForEveryInputOfEveryMenu() {
    for type in [joyConR, joyConLeft, xbox] {
        let runtime = device(type)
        for item in everyItem(runtime.inputMenu(current: nil, excluded: [], allowStick: true)) {
            let label = runtime.label(of: item.input)
            #expect((item.drawnName != nil) == (label.symbol == nil), "\(item.title)")
            #expect(item.drawnName == (label.symbol == nil ? label.name : nil), "\(item.title)")
        }
    }
}
