import Foundation
import Testing
@testable import TelekinCore

// From a gamepad's buttons and axes to the events the shell sends on: values built by hand.

private func read(_ snapshot: GamepadSnapshot, _ state: inout GamepadState, deadZone: Int = 15) -> [GamepadReportEvent] {
    let (next, events) = readGamepad(snapshot, state: state, deadZonePercent: deadZone)
    state = next
    return events
}

private nonisolated(unsafe) let buttonCases: [(String, WritableKeyPath<GamepadSnapshot, Bool>)] = [
    ("Left Shoulder", \.leftShoulder), ("Right Shoulder", \.rightShoulder),
    ("Left Trigger", \.leftTrigger), ("Right Trigger", \.rightTrigger),
    ("Button A", \.buttonA), ("Button B", \.buttonB), ("Button X", \.buttonX), ("Button Y", \.buttonY),
    ("Direction Pad Up", \.dpadUp), ("Direction Pad Left", \.dpadLeft),
    ("Direction Pad Right", \.dpadRight), ("Direction Pad Down", \.dpadDown),
    ("Button Menu", \.buttonMenu), ("Button Options", \.buttonOptions), ("Button Home", \.buttonHome),
    ("Left Thumbstick Button", \.leftThumbstickButton), ("Right Thumbstick Button", \.rightThumbstickButton),
]

@Test func everyButtonAndTriggerIsPressedThenReleased() {
    for (name, path) in buttonCases {
        var state = GamepadState()
        var snapshot = GamepadSnapshot()
        snapshot[keyPath: path] = true
        #expect(read(snapshot, &state) == [.pressed(.button(name))], "\(name)")
        #expect(read(snapshot, &state) == [], "\(name) held")
        #expect(read(GamepadSnapshot(), &state) == [.released(.button(name))], "\(name)")
    }
}

@Test func theButtonsCoverEveryButtonInputOfTheLayout() {
    let named = Set(buttonCases.map { Input.button($0.0) })
    let layoutButtons = Set(GamepadLayout.inputs.filter { $0.stick == .none })
    #expect(named == layoutButtons)
}

@Test func twoGamepadButtonsAtOnceAreBothPressed() {
    var state = GamepadState()
    var snapshot = GamepadSnapshot()
    snapshot.buttonA = true
    snapshot.rightTrigger = true
    let events = read(snapshot, &state)
    #expect(events.count == 2)
    #expect(events.contains(.pressed(.button("Button A"))) && events.contains(.pressed(.button("Right Trigger"))))
}

@Test func theLeftStickPressedUpGivesItsDirectionItsFreeStickAndAVector() {
    var state = GamepadState()
    var snapshot = GamepadSnapshot()
    snapshot.leftStick = StickVector(x: 0, y: 1)
    let events = read(snapshot, &state)
    #expect(events.first == .stickOf("Left Thumbstick", StickVector(x: 0, y: 1)), "the stick event comes first")
    #expect(events.count == 3)
    #expect(events.contains(.pressed(GamepadLayout.stickInput("Left Thumbstick", .up))))
    #expect(events.contains(.pressed(GamepadLayout.freeStick("Left Thumbstick"))))
    #expect(state.vectors["Left Thumbstick"] == StickVector(x: 0, y: 1))
}

@Test func theTwoSticksAreReadApartAndNeitherPressesTheOthersInputs() {
    var state = GamepadState()
    var snapshot = GamepadSnapshot()
    snapshot.leftStick = StickVector(x: -1, y: 0)
    snapshot.rightStick = StickVector(x: 0, y: -1)
    _ = read(snapshot, &state)
    #expect(state.pressed == [
        GamepadLayout.stickInput("Left Thumbstick", .left), GamepadLayout.freeStick("Left Thumbstick"),
        GamepadLayout.stickInput("Right Thumbstick", .down), GamepadLayout.freeStick("Right Thumbstick"),
    ])
    snapshot.leftStick = .zero
    let events = read(snapshot, &state)
    #expect(events.contains(.stickOf("Left Thumbstick", .zero)))
    #expect(events.contains(.released(GamepadLayout.freeStick("Left Thumbstick"))))
    #expect(!events.contains { if case let .released(input) = $0 { input.stickID == "Right Thumbstick" } else { false } })
    #expect(state.pressed.count == 2, "the right stick is still held")
}

@Test func aStickThroughAFullCircleCountsOneDirectionAtATime() {
    var state = GamepadState()
    var directions: [StickDirection] = []
    for degrees in stride(from: 0, through: 360, by: 10) {
        let radians = Double(degrees) * .pi / 180
        var snapshot = GamepadSnapshot()
        snapshot.rightStick = StickVector(x: cos(radians), y: sin(radians))
        let events = read(snapshot, &state)
        let pressed = StickDirection.allCases.filter { state.pressed.contains(GamepadLayout.stickInput("Right Thumbstick", $0)) }
        #expect(pressed.count == 1, "\(degrees)°")
        if let direction = pressed.first, directions.last != direction { directions.append(direction) }
        if let released = events.firstIndex(where: { if case .released = $0 { true } else { false } }),
           let pressedAt = events.firstIndex(where: { if case .pressed = $0 { true } else { false } }) {
            #expect(released < pressedAt)
        }
    }
    #expect(directions == [.right, .up, .left, .down, .right])
}

@Test func aStickAcrossTheDeadZoneAndBackUsesTheReleaseBand() {
    var state = GamepadState()
    func push(_ y: Double) -> [GamepadReportEvent] {
        var snapshot = GamepadSnapshot()
        snapshot.leftStick = StickVector(x: 0, y: y)
        return read(snapshot, &state)
    }
    #expect(push(0.12) == [], "inside the 15 % dead zone")
    #expect(push(0.2).count == 3)
    #expect(push(0.12) == [.stickOf("Left Thumbstick", .zero)], "still pressed inside the band, vector zero")
    #expect(push(0.09).count == 2, "released and the stick back to zero")
    #expect(state.pressed.isEmpty)
    #expect(state.vectors["Left Thumbstick"] == .zero)
}

@Test func theDeadZoneOfTheDeviceTypeAppliesToBothSticks() {
    var state = GamepadState()
    var snapshot = GamepadSnapshot()
    snapshot.leftStick = StickVector(x: 0.5, y: 0)
    snapshot.rightStick = StickVector(x: 0, y: 0.5)
    #expect(read(snapshot, &state, deadZone: 60) == [], "50 % is inside a 60 % dead zone")
    #expect(read(snapshot, &state, deadZone: 40).count == 6)
}

@Test func aGamepadButtonThroughTheReducerStartsItsKey() {
    let pad = DeviceType(name: "Xbox One", family: .gamepad)
    var known = KnownDeviceType(deviceType: pad, deadZonePercent: 15)
    known.configured = true
    known.connectedCount = 1
    let row = mapping([], .button("Button A"), key("F12"))
    known.mappings = [row]
    var app = AppState(devices: [known])
    var state = GamepadState()
    var snapshot = GamepadSnapshot()
    var outputs: [Output] = []
    for down in [true, false] {
        snapshot.buttonA = down
        for event in read(snapshot, &state) {
            let reducerEvent: Event? = switch event {
            case let .pressed(input): .inputPressed(pad, input)
            case let .released(input): .inputReleased(pad, input)
            case .stickOf: nil
            }
            guard let reducerEvent else { continue }
            let (next, out) = reduce(app, reducerEvent, now: t0)
            app = next
            outputs += out
        }
    }
    #expect(outputs == [.actionStarted(row), .actionEnded(row)])
}
