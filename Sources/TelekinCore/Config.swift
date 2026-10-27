import Foundation

/// The spec's `config` block.
public struct Config: Equatable, Sendable {
    public var defaultDeadZonePercent: Int
    /// At 100 % the stick never leaves the dead zone and every stick mapping goes silently dead.
    public var maxDeadZonePercent = 90
    public var deadZoneStepPercent = 5
    public var tapDuration: TimeInterval
    public var recordingTimeout: TimeInterval
    /// How long precise stick mode keeps the full report mode after the last input.
    public var fullModeLinger: TimeInterval

    /// While recording, the stick counts only when pushed this far, so a
    /// wobble (e.g. clicking the stick) doesn't end up in the chain.
    public var recordingStickPercent = 50

    public func recordingDeadZone(_ deadZonePercent: Int) -> Int { max(deadZonePercent, recordingStickPercent) }

    public static let standard = Config(
        defaultDeadZonePercent: 15,
        tapDuration: 0.3,
        recordingTimeout: 10,
        fullModeLinger: 120
    )
}
