/// Which overlay the pending timer and fade-out belong to: only the latest
/// `show()` may still close the panel, so a replaced overlay's timer or fade
/// never hides its successor.
public struct OverlayLifecycle: Sendable {
    private var current = 0

    public init() {}

    /// Starts a new overlay; the returned ticket is what its close work must hold.
    public mutating func show() -> Int {
        current += 1
        return current
    }

    public func isCurrent(_ ticket: Int) -> Bool { ticket == current }
}
