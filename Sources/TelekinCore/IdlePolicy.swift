import Foundation

/// When a Joy-Con that nobody uses goes back to simple report mode.
/// In full mode it reports ~86 times a second and macOS never sees it idle;
/// in simple mode it reports only on change, so macOS disconnects it after its
/// own idle time (about 15 minutes), as it would without Telekin.
public struct IdlePolicy: Equatable, Sendable {
    public var limit: TimeInterval

    // TODO(feat): a setting for the idle time (the spec says "comes later").
    public static let standard = IdlePolicy(limit: 120)

    /// `lastActivity` is the last press, release or stick move beyond the dead zone.
    public func shouldSleep(lastActivity: Date, now: Date, holdingInput: Bool, asleep: Bool) -> Bool {
        !asleep && !holdingInput && now.timeIntervalSince(lastActivity) >= limit
    }
}
