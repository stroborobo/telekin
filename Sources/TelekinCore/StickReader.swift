/// What one stick sample means: the direction it presses (nil inside the dead
/// zone) and its position after the dead zone. Joy-Con and gamepad read their
/// sticks through this one reader.
public struct StickReading: Equatable, Sendable {
    public var direction: StickDirection?
    public var vector: StickVector
    public var free: Bool { direction != nil }

    public static let neutral = StickReading(direction: nil, vector: .zero)

    /// How far inside the dead zone a pressed stick still counts as pressed.
    static let releaseBand = Double(Config.standard.stickReleaseBandPercent) / 100
    /// How much stronger the other axis must be before the direction switches.
    static let switchRatio = 1 + Double(Config.standard.stickSwitchPercent) / 100

    /// `x` and `y` run -1…1, up is positive. `held` is the direction the stick
    /// pressed before: it is released only a bit inside the dead zone and keeps
    /// its direction near the diagonal, so it doesn't flicker at either boundary.
    public static func read(x: Double, y: Double, deadZonePercent: Int, held: StickDirection?) -> StickReading {
        let magnitude = min(1, (x * x + y * y).squareRoot())
        let deadZone = Double(deadZonePercent) / 100
        let threshold = held != nil ? max(0, deadZone - releaseBand) : deadZone
        guard magnitude > threshold, magnitude > 0 else { return .neutral }
        let direction = direction(x: x, y: y, held: held)
        guard magnitude > deadZone, deadZone < 1 else { return StickReading(direction: direction, vector: .zero) }
        let scale = (magnitude - deadZone) / (1 - deadZone) / magnitude
        return StickReading(direction: direction, vector: StickVector(x: x * scale, y: y * scale))
    }

    private static func direction(x: Double, y: Double, held: StickDirection?) -> StickDirection {
        func along(_ d: StickDirection) -> Double {
            switch d {
            case .up: y
            case .down: -y
            case .right: x
            case .left: -x
            }
        }
        let stronger: StickDirection = abs(y) >= abs(x) ? (y > 0 ? .up : .down) : (x > 0 ? .right : .left)
        guard let held, held != stronger, along(held) > 0 else { return stronger }
        return along(stronger) > along(held) * switchRatio ? stronger : held
    }
}
