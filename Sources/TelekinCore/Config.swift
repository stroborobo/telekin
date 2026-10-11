import Foundation

/// The spec's `config` block.
public struct Config: Equatable, Sendable {
    public var defaultDeadZonePercent: Int
    public var tapDuration: TimeInterval
    public var detectionTimeout: TimeInterval

    public static let standard = Config(
        defaultDeadZonePercent: 15,
        tapDuration: 0.3,
        detectionTimeout: 10
    )
}
