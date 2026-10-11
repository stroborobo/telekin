/// How fast continuous actions move: speed grows with the square of the
/// deflection, so small pushes are precise and full ones fast.
public enum StickCurve {
    /// Velocity in points (or scroll pixels) per second, y positive upwards.
    public static func velocity(_ stick: StickVector, maxSpeed: Double) -> StickVector {
        let magnitude = min(1, (stick.x * stick.x + stick.y * stick.y).squareRoot())
        return StickVector(x: stick.x * magnitude * maxSpeed, y: stick.y * magnitude * maxSpeed)
    }
}
