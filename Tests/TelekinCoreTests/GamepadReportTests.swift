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

/// Whether `actual` is `leading` in this order (stick vectors to within a hundredth), then exactly the `released`
/// events in any order, then exactly the `pressed` events in any order. A sample's releases come before its presses;
/// the order inside each group is that of a `Set` and not fixed.
private func sampleIs(_ actual: [GamepadReportEvent], leading: [GamepadReportEvent] = [],
                      released: [Input] = [], pressed: [Input] = []) -> Bool {
    guard actual.count == leading.count + released.count + pressed.count else { return false }
    for (a, e) in zip(actual, leading) {
        if case let .stickOf(aid, av) = a, case let .stickOf(eid, ev) = e {
            guard aid == eid, abs(av.x - ev.x) < 0.01, abs(av.y - ev.y) < 0.01 else { return false }
        } else if a != e { return false }
    }
    func names(_ events: ArraySlice<GamepadReportEvent>) -> [String] { events.map { "\($0)" }.sorted() }
    let rest = actual.dropFirst(leading.count)
    return names(rest.prefix(released.count)) == names(released.map { .released($0) }[...])
        && names(rest.dropFirst(released.count)) == names(pressed.map { .pressed($0) }[...])
}

private let leftID = GamepadLayout.leftStick
private let rightID = GamepadLayout.rightStick

@Test func twoGamepadButtonsAtOnceAreBothPressed() {
    var state = GamepadState()
    var snapshot = GamepadSnapshot()
    snapshot.buttonA = true
    snapshot.rightTrigger = true
    #expect(sampleIs(read(snapshot, &state), pressed: [.button("Button A"), .button("Right Trigger")]))
}

@Test func theLeftStickPressedUpGivesItsStickEventFirstThenItsDirectionAndItsFreeStick() {
    var state = GamepadState()
    var snapshot = GamepadSnapshot()
    snapshot.leftStick = StickVector(x: 0, y: 1)
    let events = read(snapshot, &state)
    #expect(sampleIs(events, leading: [.stickOf(leftID, StickVector(x: 0, y: 1))],
                     pressed: [GamepadLayout.stickInput(leftID, .up), GamepadLayout.freeStick(leftID)]))
    #expect(state.vectors[leftID] == StickVector(x: 0, y: 1))
}

@Test func theTwoSticksAreReadApartAndNeitherPressesTheOthersInputs() {
    var state = GamepadState()
    var snapshot = GamepadSnapshot()
    snapshot.leftStick = StickVector(x: -1, y: 0)
    snapshot.rightStick = StickVector(x: 0, y: -1)
    #expect(sampleIs(read(snapshot, &state),
                     leading: [.stickOf(leftID, StickVector(x: -1, y: 0)), .stickOf(rightID, StickVector(x: 0, y: -1))],
                     pressed: [GamepadLayout.stickInput(leftID, .left), GamepadLayout.freeStick(leftID),
                               GamepadLayout.stickInput(rightID, .down), GamepadLayout.freeStick(rightID)]))
    snapshot.leftStick = .zero
    #expect(sampleIs(read(snapshot, &state), leading: [.stickOf(leftID, .zero)],
                     released: [GamepadLayout.stickInput(leftID, .left), GamepadLayout.freeStick(leftID)]))
    #expect(state.pressed == [GamepadLayout.stickInput(rightID, .down), GamepadLayout.freeStick(rightID)])
}

@Test func withinOneSampleTheLeftStickComesBeforeTheRightThenReleasesThenPresses() {
    var state = GamepadState()
    var first = GamepadSnapshot()
    first.buttonA = true
    first.leftStick = StickVector(x: 0, y: 1)
    first.rightStick = StickVector(x: 1, y: 0)
    _ = read(first, &state)
    var second = GamepadSnapshot()
    second.buttonB = true
    second.leftStick = StickVector(x: -1, y: 0)
    second.rightStick = .zero
    #expect(sampleIs(read(second, &state),
                     leading: [.stickOf(leftID, StickVector(x: -1, y: 0)), .stickOf(rightID, .zero)],
                     released: [.button("Button A"), GamepadLayout.stickInput(leftID, .up),
                                GamepadLayout.stickInput(rightID, .right), GamepadLayout.freeStick(rightID)],
                     pressed: [.button("Button B"), GamepadLayout.stickInput(leftID, .left)]))
}

@Test func aStickThroughAFullCircleCountsOneDirectionAtATime() {
    var state = GamepadState()
    var previous: StickDirection?
    for (step, degrees) in stride(from: 0, through: 360, by: 10).enumerated() {
        let radians = Double(degrees) * .pi / 180
        var snapshot = GamepadSnapshot()
        snapshot.rightStick = StickVector(x: cos(radians), y: sin(radians))
        let direction = circleDirections[step]
        let leading: [GamepadReportEvent] = [.stickOf(rightID, StickVector(x: cos(radians), y: sin(radians)))]
        let events = read(snapshot, &state)
        if let previous, previous != direction {
            // Release before press: a switch never holds both.
            #expect(sampleIs(events, leading: leading, released: [GamepadLayout.stickInput(rightID, previous)],
                             pressed: [GamepadLayout.stickInput(rightID, direction)]), "\(degrees)°")
        } else if previous == nil {
            #expect(sampleIs(events, leading: leading,
                             pressed: [GamepadLayout.stickInput(rightID, direction), GamepadLayout.freeStick(rightID)]), "\(degrees)°")
        } else {
            #expect(sampleIs(events, leading: leading), "\(degrees)°")
        }
        #expect(StickDirection.allCases.filter { state.pressed.contains(GamepadLayout.stickInput(rightID, $0)) } == [direction])
        previous = direction
    }
    #expect(state.pressed == [GamepadLayout.stickInput(rightID, .right), GamepadLayout.freeStick(rightID)])
}

@Test func aStickAcrossTheDeadZoneAndBackUsesTheReleaseBand() {
    var state = GamepadState()
    func push(_ y: Double) -> [GamepadReportEvent] {
        var snapshot = GamepadSnapshot()
        snapshot.leftStick = StickVector(x: 0, y: y)
        return read(snapshot, &state)
    }
    #expect(push(0.12) == [], "inside the 15 % dead zone")
    #expect(sampleIs(push(0.2), leading: [.stickOf(leftID, StickVector(x: 0, y: 0.05 / 0.85))],
                     pressed: [GamepadLayout.stickInput(leftID, .up), GamepadLayout.freeStick(leftID)]))
    #expect(push(0.12) == [.stickOf(leftID, .zero)], "still pressed inside the band, vector zero")
    #expect(sampleIs(push(0.09), released: [GamepadLayout.stickInput(leftID, .up), GamepadLayout.freeStick(leftID)]))
    #expect(state.pressed.isEmpty)
    #expect(state.vectors[leftID] == .zero)
}

@Test func theDeadZoneOfTheDeviceTypeAppliesToBothSticks() {
    var state = GamepadState()
    var snapshot = GamepadSnapshot()
    snapshot.leftStick = StickVector(x: 0.5, y: 0)
    snapshot.rightStick = StickVector(x: 0, y: 0.5)
    #expect(read(snapshot, &state, deadZone: 60) == [], "50 % is inside a 60 % dead zone")
    // Past a 40 % dead zone: (50 − 40) / 60 of the way.
    let vector = 0.1 / 0.6
    #expect(sampleIs(read(snapshot, &state, deadZone: 40),
                     leading: [.stickOf(leftID, StickVector(x: vector, y: 0)), .stickOf(rightID, StickVector(x: 0, y: vector))],
                     pressed: [GamepadLayout.stickInput(leftID, .right), GamepadLayout.freeStick(leftID),
                               GamepadLayout.stickInput(rightID, .up), GamepadLayout.freeStick(rightID)]))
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
