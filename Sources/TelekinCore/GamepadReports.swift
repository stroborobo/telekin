/// What a gamepad's inputs say at one moment: the buttons GameController
/// exposes as pressed or not (a button the device doesn't have is false) and
/// the two sticks' axes, -1…1, up positive.
public struct GamepadSnapshot: Equatable, Sendable {
    public var leftShoulder = false, rightShoulder = false, leftTrigger = false, rightTrigger = false
    public var buttonA = false, buttonB = false, buttonX = false, buttonY = false
    public var dpadUp = false, dpadLeft = false, dpadRight = false, dpadDown = false
    public var buttonMenu = false, buttonOptions = false, buttonHome = false
    public var leftThumbstickButton = false, rightThumbstickButton = false
    /// Raw axes, not yet past the dead zone.
    public var leftStick = StickVector.zero, rightStick = StickVector.zero

    public init() {}
}

/// What the shell remembers of one connected gamepad between samples.
public struct GamepadState: Equatable, Sendable {
    public var pressed: Set<Input> = []
    public var heldDirection: [String: StickDirection] = [:]
    public var vectors: [String: StickVector] = [:]
    public init() {}
}

/// What a gamepad sample means for the rest of the app.
public enum GamepadReportEvent: Equatable, Sendable {
    case pressed(Input)
    case released(Input)
    /// One stick's position, by its key ("Left Thumbstick").
    case stickOf(String, StickVector)
}

/// Turns the gamepad's current inputs and its last state into the next state
/// and the events: the stick events first, then releases, then presses.
public func readGamepad(_ gamepad: GamepadSnapshot, state: GamepadState,
                        deadZonePercent: Int) -> (GamepadState, [GamepadReportEvent]) {
    var next = state
    var events: [GamepadReportEvent] = []
    var pressed = Set<Input>()
    func add(_ input: Input, _ down: Bool) { if down { pressed.insert(input) } }
    add(.button("Left Shoulder"), gamepad.leftShoulder)
    add(.button("Right Shoulder"), gamepad.rightShoulder)
    add(.button("Left Trigger"), gamepad.leftTrigger)
    add(.button("Right Trigger"), gamepad.rightTrigger)
    add(.button("Button A"), gamepad.buttonA)
    add(.button("Button B"), gamepad.buttonB)
    add(.button("Button X"), gamepad.buttonX)
    add(.button("Button Y"), gamepad.buttonY)
    add(.button("Direction Pad Up"), gamepad.dpadUp)
    add(.button("Direction Pad Left"), gamepad.dpadLeft)
    add(.button("Direction Pad Right"), gamepad.dpadRight)
    add(.button("Direction Pad Down"), gamepad.dpadDown)
    add(.button("Button Menu"), gamepad.buttonMenu)
    add(.button("Button Options"), gamepad.buttonOptions)
    add(.button("Button Home"), gamepad.buttonHome)
    add(GamepadLayout.stickButton(GamepadLayout.leftStick), gamepad.leftThumbstickButton)
    add(GamepadLayout.stickButton(GamepadLayout.rightStick), gamepad.rightThumbstickButton)

    for (id, stick) in [(GamepadLayout.leftStick, gamepad.leftStick), (GamepadLayout.rightStick, gamepad.rightStick)] {
        let read = GamepadStick.read(x: stick.x, y: stick.y, deadZonePercent: deadZonePercent, held: next.heldDirection[id])
        next.heldDirection[id] = read.direction
        if let direction = read.direction {
            pressed.insert(GamepadLayout.stickInput(id, direction))
            pressed.insert(GamepadLayout.freeStick(id))
        }
        if read.vector != (next.vectors[id] ?? .zero) {
            next.vectors[id] = read.vector
            events.append(.stickOf(id, read.vector))
        }
    }

    // Release before press, so a stick moving from up to left never holds both.
    for input in next.pressed.subtracting(pressed) { events.append(.released(input)) }
    for input in pressed.subtracting(next.pressed) { events.append(.pressed(input)) }
    next.pressed = pressed
    return (next, events)
}
