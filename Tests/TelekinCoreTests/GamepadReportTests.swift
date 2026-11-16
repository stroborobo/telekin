import Foundation
import Testing
@testable import TelekinCore

// From a gamepad's buttons and axes to the events the shell sends on: values built by hand.

private let pad = DeviceType(name: "Xbox One", family: .gamepad)

private func read(_ snapshot: GamepadSnapshot, _ state: inout GamepadState, deadZone: Int = 15) -> [DeviceEvent] {
    let (next, events) = readGamepad(snapshot, type: pad, state: state, deadZonePercent: deadZone)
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
        #expect(read(snapshot, &state) == [.pressed(pad, inputNamed(name))], "\(name)")
        #expect(read(snapshot, &state) == [], "\(name) held")
        #expect(read(GamepadSnapshot(), &state) == [.released(pad, inputNamed(name))], "\(name)")
    }
}

@Test func theButtonsCoverEveryButtonInputOfTheLayout() {
    let named = Set(buttonCases.map { inputNamed($0.0) })
    let layoutButtons = Set(GamepadLayout.inputs.filter { $0.movedStick == nil })
    #expect(named == layoutButtons)
}

/// Whether `actual` is `leading` in this order (stick vectors to within a hundredth), then exactly the `released`
/// events in any order, then exactly the `pressed` events in any order. A sample's releases come before its presses;
/// the order inside each group is that of a `Set` and not fixed.
private func sampleIs(_ actual: [DeviceEvent], leading: [DeviceEvent] = [],
                      released: [Input] = [], pressed: [Input] = []) -> Bool {
    guard actual.count == leading.count + released.count + pressed.count else { return false }
    for (a, e) in zip(actual, leading) {
        if case let .stick(actualPad, id: aid, av) = a, case let .stick(expectedPad, id: eid, ev) = e {
            guard actualPad == expectedPad, aid == eid, abs(av.x - ev.x) < 0.01, abs(av.y - ev.y) < 0.01 else { return false }
        } else if a != e { return false }
    }
    func names(_ events: ArraySlice<DeviceEvent>) -> [String] { events.map { "\($0)" }.sorted() }
    let rest = actual.dropFirst(leading.count)
    return names(rest.prefix(released.count)) == names(released.map { .released(pad, $0) }[...])
        && names(rest.dropFirst(released.count)) == names(pressed.map { .pressed(pad, $0) }[...])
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
    #expect(sampleIs(events, leading: [.stick(pad, id: leftID, StickVector(x: 0, y: 1))],
                     pressed: [GamepadLayout.stickInput(.left, .up), GamepadLayout.freeStick(.left)]))
    #expect(state.vectors[leftID] == StickVector(x: 0, y: 1))
}

@Test func theTwoSticksAreReadApartAndNeitherPressesTheOthersInputs() {
    var state = GamepadState()
    var snapshot = GamepadSnapshot()
    snapshot.leftStick = StickVector(x: -1, y: 0)
    snapshot.rightStick = StickVector(x: 0, y: -1)
    #expect(sampleIs(read(snapshot, &state),
                     leading: [.stick(pad, id: leftID, StickVector(x: -1, y: 0)), .stick(pad, id: rightID, StickVector(x: 0, y: -1))],
                     pressed: [GamepadLayout.stickInput(.left, .left), GamepadLayout.freeStick(.left),
                               GamepadLayout.stickInput(.right, .down), GamepadLayout.freeStick(.right)]))
    snapshot.leftStick = .zero
    #expect(sampleIs(read(snapshot, &state), leading: [.stick(pad, id: leftID, .zero)],
                     released: [GamepadLayout.stickInput(.left, .left), GamepadLayout.freeStick(.left)]))
    #expect(state.pressed == [GamepadLayout.stickInput(.right, .down), GamepadLayout.freeStick(.right)])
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
                     leading: [.stick(pad, id: leftID, StickVector(x: -1, y: 0)), .stick(pad, id: rightID, .zero)],
                     released: [.button("Button A"), GamepadLayout.stickInput(.left, .up),
                                GamepadLayout.stickInput(.right, .right), GamepadLayout.freeStick(.right)],
                     pressed: [.button("Button B"), GamepadLayout.stickInput(.left, .left)]))
}

@Test func aStickThroughAFullCircleCountsOneDirectionAtATime() {
    var state = GamepadState()
    var previous: StickDirection?
    for (step, degrees) in stride(from: 0, through: 360, by: 10).enumerated() {
        let radians = Double(degrees) * .pi / 180
        var snapshot = GamepadSnapshot()
        snapshot.rightStick = StickVector(x: cos(radians), y: sin(radians))
        let direction = circleDirections[step]
        let leading: [DeviceEvent] = [.stick(pad, id: rightID, StickVector(x: cos(radians), y: sin(radians)))]
        let events = read(snapshot, &state)
        if let previous, previous != direction {
            // Release before press: a switch never holds both.
            #expect(sampleIs(events, leading: leading, released: [GamepadLayout.stickInput(.right, previous)],
                             pressed: [GamepadLayout.stickInput(.right, direction)]), "\(degrees)°")
        } else if previous == nil {
            #expect(sampleIs(events, leading: leading,
                             pressed: [GamepadLayout.stickInput(.right, direction), GamepadLayout.freeStick(.right)]), "\(degrees)°")
        } else {
            #expect(sampleIs(events, leading: leading), "\(degrees)°")
        }
        #expect(StickDirection.allCases.filter { state.pressed.contains(GamepadLayout.stickInput(.right, $0)) } == [direction])
        previous = direction
    }
    #expect(state.pressed == [GamepadLayout.stickInput(.right, .right), GamepadLayout.freeStick(.right)])
}

@Test func aStickAcrossTheDeadZoneAndBackUsesTheReleaseBand() {
    var state = GamepadState()
    func push(_ y: Double) -> [DeviceEvent] {
        var snapshot = GamepadSnapshot()
        snapshot.leftStick = StickVector(x: 0, y: y)
        return read(snapshot, &state)
    }
    #expect(push(0.12) == [], "inside the 15 % dead zone")
    #expect(sampleIs(push(0.2), leading: [.stick(pad, id: leftID, StickVector(x: 0, y: 0.05 / 0.85))],
                     pressed: [GamepadLayout.stickInput(.left, .up), GamepadLayout.freeStick(.left)]))
    #expect(push(0.12) == [.stick(pad, id: leftID, .zero)], "still pressed inside the band, vector zero")
    #expect(sampleIs(push(0.09), released: [GamepadLayout.stickInput(.left, .up), GamepadLayout.freeStick(.left)]))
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
                     leading: [.stick(pad, id: leftID, StickVector(x: vector, y: 0)), .stick(pad, id: rightID, StickVector(x: 0, y: vector))],
                     pressed: [GamepadLayout.stickInput(.left, .right), GamepadLayout.freeStick(.left),
                               GamepadLayout.stickInput(.right, .up), GamepadLayout.freeStick(.right)]))
}

@Test func aGamepadButtonThroughTheReducerStartsItsKey() {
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
            guard let reducerEvent = event.reducerEvent else { continue }
            let (next, out) = reduce(app, reducerEvent, now: t0)
            app = next
            outputs += out
        }
    }
    #expect(outputs == [.actionStarted(row), .actionEnded(row)])
}
