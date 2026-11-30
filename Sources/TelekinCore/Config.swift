import Foundation

/// The spec's `config` block.
public struct Config: Equatable, Sendable {
    public var defaultDeadZonePercent: Int
    /// At 100 % the stick never leaves the dead zone and every stick mapping goes silently dead.
    public var maxDeadZonePercent = 90
    public var deadZoneStepPercent = 5
    /// A pressed stick counts as released only this many points of deflection inside the dead zone.
    public var stickReleaseBandPercent = 5
    /// A pressed direction stays until the other axis is this many percent stronger.
    public var stickSwitchPercent = 25
    public var tapDuration: TimeInterval
    public var recordingTimeout: TimeInterval
    /// How long precise stick mode keeps the full report mode after the last input.
    public var fullModeLinger: TimeInterval
    /// The battery overlay also shows once when the level drops to this percentage or below (and at 0).
    public var batteryLowPercent = 25
    public var overlayDuration: TimeInterval = 4
    /// macOS shows its own pill for about 4 s after a connect; Telekin's waits until it is gone.
    public var overlayConnectDelay: TimeInterval = 4.5

    /// Cut from the front of an app's name, with the space after it, for `KnownApp.shownName`; compared
    /// case-sensitively, the first that fits wins.
    public var appNamePrefixes = ["Microsoft", "Adobe", "Google"]

    /// While recording, the stick counts only when pushed this far, so a
    /// wobble (e.g. clicking the stick) doesn't end up in the chain.
    public var recordingStickPercent = 50

    /// The nearest step within `0…maxDeadZonePercent`; the slider sets only these.
    public func snappedDeadZone(_ value: Double) -> Int {
        let step = Double(deadZoneStepPercent)
        return min(maxDeadZonePercent, max(0, Int((value / step).rounded() * step)))
    }

    /// One step up or down from `percent` (a stored value between steps moves to the next step in that direction).
    public func steppedDeadZone(_ percent: Int, up: Bool) -> Int {
        let step = deadZoneStepPercent
        let next = up ? (percent / step + 1) * step : ((percent + step - 1) / step - 1) * step
        return min(maxDeadZonePercent, max(0, next))
    }

    public func recordingDeadZone(_ deadZonePercent: Int) -> Int { max(deadZonePercent, recordingStickPercent) }

    public static let standard = Config(
        defaultDeadZonePercent: 15,
        tapDuration: 0.3,
        recordingTimeout: 10,
        fullModeLinger: 120
    )
}
