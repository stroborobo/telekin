import Foundation

/// The spec's `config` block.
public struct Config: Equatable, Sendable {
    public var defaultDeadZonePercent: Int
    public var tapDuration: TimeInterval
    public var detectionTimeout: TimeInterval

    /// While detecting, the stick counts only when pushed this far, so a
    /// wobble (e.g. clicking the stick) doesn't end up in the chain.
    public var detectionStickPercent = 50

    public func detectionDeadZone(_ deadZonePercent: Int) -> Int { max(deadZonePercent, detectionStickPercent) }

    public static let standard = Config(
        defaultDeadZonePercent: 15,
        tapDuration: 0.3,
        detectionTimeout: 10
    )
}
