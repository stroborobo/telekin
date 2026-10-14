/// The 8 directions of the hat a Joy-Con reports in simple mode.
public enum Hat: Equatable, Sendable {
    case up, upRight, right, downRight, down, downLeft, left, upLeft
}

/// What one simple-mode report (0x3F) says: the buttons, and the stick only as
/// a hat (nil = neutral). There is no analog position.
public struct SimpleSample: Equatable, Sendable {
    public var pressed: Set<Input>
    public var hat: Hat?
}

extension JoyConLayout {
    /// Decodes a simple-mode report. The bit table is not the one of the full
    /// report. Right side measured on 2026-10-14 (each button three times, the
    /// hat by turning the stick); the left side is a guess from the same
    /// positions and the generic layout, unverified.
    public func decodeSimple(_ report: [UInt8]) -> SimpleSample? {
        guard report.count >= 4, report[0] == 0x3F else { return nil }
        let table = side == .right ? Self.simpleRight : Self.simpleLeft
        let pressed = Set(table.filter { report[$0.byte] & $0.mask != 0 }.map(\.input))
        // Neutral is 8; 0...7 run clockwise, starting at "left" on the right
        // Joy-Con. TODO(fix): the left Joy-Con's hat order is unverified; it is
        // assumed turned by half a circle.
        let order: [Hat] = [.left, .upLeft, .up, .upRight, .right, .downRight, .down, .downLeft]
        let value = Int(report[3])
        guard value < 8 else { return SimpleSample(pressed: pressed, hat: nil) }
        return SimpleSample(pressed: pressed, hat: order[(value + (side == .left ? 4 : 0)) % 8])
    }

    private static let simpleRight: [(input: Input, byte: Int, mask: UInt8)] = [
        (.button("A"), 1, 0x01), (.button("X"), 1, 0x02), (.button("B"), 1, 0x04), (.button("Y"), 1, 0x08),
        (.button("SL"), 1, 0x10), (.button("SR"), 1, 0x20),
        (.button("+"), 2, 0x02), (.button("Stick press"), 2, 0x08), (.button("Home"), 2, 0x10),
        (.button("R"), 2, 0x40), (.button("ZR"), 2, 0x80),
    ]

    private static let simpleLeft: [(input: Input, byte: Int, mask: UInt8)] = [
        (.button("Right"), 1, 0x01), (.button("Up"), 1, 0x02), (.button("Down"), 1, 0x04), (.button("Left"), 1, 0x08),
        (.button("SL"), 1, 0x10), (.button("SR"), 1, 0x20),
        (.button("−"), 2, 0x01), (.button("Stick press"), 2, 0x04), (.button("Capture"), 2, 0x20),
        (.button("L"), 2, 0x40), (.button("ZL"), 2, 0x80),
    ]
}

/// What a hat value means for the stick inputs and for continuous actions.
public struct SimpleStick: Equatable, Sendable {
    public var pressed: Set<Input>
    public var vector: StickVector

    /// The fixed deflection of mouse and scroll in simple stick mode: half of
    /// the precise maximum.
    public static let deflection = 0.5
}

/// Up, down, left and right press that direction; a diagonal presses at most
/// one, the already held neighbour if there is one, else the vertical. The free
/// stick is pressed for all 8 values. The vector is the hat's direction at a
/// fixed length.
public func simpleStick(hat: Hat?, previous: Set<Input>) -> SimpleStick {
    guard let hat else { return SimpleStick(pressed: [], vector: .zero) }
    let (vertical, horizontal): (StickDirection?, StickDirection?) = switch hat {
    case .up: (.up, nil)
    case .down: (.down, nil)
    case .left: (nil, .left)
    case .right: (nil, .right)
    case .upRight: (.up, .right)
    case .upLeft: (.up, .left)
    case .downRight: (.down, .right)
    case .downLeft: (.down, .left)
    }
    let directions = [vertical, horizontal].compactMap { $0 }
    let held = directions.first { previous.contains(.stick($0)) }
    let direction = held ?? vertical ?? horizontal!
    let x = Double((horizontal == .right ? 1 : 0) - (horizontal == .left ? 1 : 0))
    let y = Double((vertical == .up ? 1 : 0) - (vertical == .down ? 1 : 0))
    let length = (x * x + y * y).squareRoot()
    return SimpleStick(pressed: [.stick(direction), .freeStick],
                       vector: StickVector(x: x / length * SimpleStick.deflection, y: y / length * SimpleStick.deflection))
}
