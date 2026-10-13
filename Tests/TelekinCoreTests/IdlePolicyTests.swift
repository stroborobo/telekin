import Foundation
import Testing
@testable import TelekinCore

private let policy = IdlePolicy.standard
private let limit = policy.limit

@Test func aJoyConSleepsOnceIdleForTheLimit() {
    #expect(!policy.shouldSleep(lastActivity: t0, now: t0 + limit - 1, holdingInput: false, asleep: false))
    #expect(policy.shouldSleep(lastActivity: t0, now: t0 + limit, holdingInput: false, asleep: false))
}

@Test func aHeldInputIsNeverIdle() {
    #expect(!policy.shouldSleep(lastActivity: t0, now: t0 + limit * 10, holdingInput: true, asleep: false))
}

@Test func aSleepingJoyConIsNotPutToSleepAgain() {
    #expect(!policy.shouldSleep(lastActivity: t0, now: t0 + limit * 10, holdingInput: false, asleep: true))
}

@Test func theLimitStaysWellBelowMacOSsOwnIdleDisconnect() {
    // macOS disconnects an idle controller after about 15 minutes; sleeping
    // earlier is what lets it count the idle time.
    #expect(limit <= 5 * 60)
}
