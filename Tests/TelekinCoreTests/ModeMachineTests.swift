import Foundation
import Testing
@testable import TelekinCore

private let linger = Config.standard.fullModeLinger

private func machine(_ mode: StickMode = .precise) -> ModeMachine {
    ModeMachine(stickMode: mode, now: t0)
}

@Test func aFullReportInPreciseModeUsesTheAnalogStick() {
    var m = machine()
    let (source, commands) = m.receivedFull(now: t0 + 1)
    #expect(source == .analog)
    #expect(commands == [])
}

@Test func theFirstSimpleReportWakesTheJoyConAndAsksForFullMode() {
    var m = machine()
    let (source, commands) = m.receivedSimple(now: t0 + 1)
    #expect(commands == [.requestFull])
    #expect(source == .ignored)
}

@Test func theStickStaysIgnoredUntilAFullReportConfirmsTheMode() {
    var m = machine()
    _ = m.receivedSimple(now: t0 + 1)
    #expect(m.receivedSimple(now: t0 + 1.2).source == .ignored)
    #expect(m.receivedFull(now: t0 + 1.3).source == .analog)
    #expect(m.receivedFull(now: t0 + 1.4).source == .analog)
}

@Test func theFullModeRequestIsRepeatedAtMostOncePerSecondWhileWaiting() {
    var m = machine()
    #expect(m.receivedSimple(now: t0 + 1).commands == [.requestFull])
    #expect(m.receivedSimple(now: t0 + 1.5).commands == [])
    #expect(m.receivedSimple(now: t0 + 2.1).commands == [.requestFull])
}

@Test func anUnusedJoyConGoesToSimpleModeAfterTheLinger() {
    var m = machine()
    #expect(m.tick(now: t0 + linger - 1, holdingInput: false) == [])
    #expect(m.tick(now: t0 + linger, holdingInput: false) == [.requestSimple])
    #expect(m.tick(now: t0 + linger + 10, holdingInput: false) == [])
}

@Test func activityRestartsTheLinger() {
    var m = machine()
    m.activity(now: t0 + 100)
    #expect(m.tick(now: t0 + linger + 50, holdingInput: false) == [])
    #expect(m.tick(now: t0 + 100 + linger, holdingInput: false) == [.requestSimple])
}

@Test func aHeldInputKeepsTheFullMode() {
    var m = machine()
    #expect(m.tick(now: t0 + linger * 10, holdingInput: true) == [])
}

@Test func afterSleepingTheNextSimpleReportWakesItAgain() {
    var m = machine()
    _ = m.tick(now: t0 + linger, holdingInput: false)
    #expect(m.receivedSimple(now: t0 + linger + 30).commands == [.requestFull])
    _ = m.receivedFull(now: t0 + linger + 30.1)
    #expect(m.tick(now: t0 + linger + 31, holdingInput: false) == [])
}

@Test func simpleStickModeNeverAsksForFullModeOnceTheBatteryWasRead() {
    var m = machine(.simple)
    _ = m.batteryRead(now: t0)
    let (source, commands) = m.receivedSimple(now: t0 + 1)
    #expect(source == .hat)
    #expect(commands == [])
    #expect(m.tick(now: t0 + linger * 5, holdingInput: false) == [])
}

@Test func simpleStickModeGoesBackWhenTheJoyConReportsFullModeAfterTheBatteryRead() {
    var m = machine(.simple)
    _ = m.batteryRead(now: t0)
    let (source, commands) = m.receivedFull(now: t0 + 2)
    #expect(source == .ignored)
    #expect(commands == [.requestSimple])
    #expect(m.receivedFull(now: t0 + 2.5).commands == [])
}

@Test func switchingTheStickModeSwitchesTheReportMode() {
    var m = machine()
    #expect(m.stickModeChanged(to: .simple, now: t0 + 1) == [.requestSimple])
    #expect(m.stickModeChanged(to: .precise, now: t0 + 2) == [.requestFull])
    #expect(m.receivedSimple(now: t0 + 2.1).source == .ignored)
    #expect(m.receivedFull(now: t0 + 2.2).source == .analog)
}

@Test func switchingToTheSameModeDoesNothing() {
    var m = machine()
    #expect(m.stickModeChanged(to: .precise, now: t0 + 1) == [])
}

// MARK: Battery read

@Test func theFirstFullReportAfterConnectIsNotReadForBatteryButLaterOnesAre() {
    var m = machine()
    #expect(m.readsBattery() == false)
    #expect(m.readsBattery() == true)
    #expect(m.readsBattery() == true)
}

@Test func simpleModeHoldsFullModeUntilTheBatteryWasRead() {
    var m = machine(.simple)
    #expect(m.receivedFull(now: t0 + 1) == (.ignored, []))
    #expect(m.receivedFull(now: t0 + 5) == (.ignored, []))
    _ = m.readsBattery()
    _ = m.readsBattery()
    #expect(m.batteryRead(now: t0 + 2) == [.requestSimple])
    #expect(m.receivedFull(now: t0 + 10).commands == [.requestSimple])
}

@Test func simpleModeRequestsSimpleOnlyOncePerReadAndPreciseNever() {
    var simple = machine(.simple)
    #expect(simple.batteryRead(now: t0 + 2) == [.requestSimple])
    #expect(simple.batteryRead(now: t0 + 2) == [])
    var precise = machine()
    #expect(precise.batteryRead(now: t0) == [])
}

@Test func aLostFullModeRequestInSimpleModeIsRepeatedAtMostOncePerSecond() {
    var m = machine(.simple)
    #expect(m.tick(now: t0 + 0.5, holdingInput: false) == [])
    #expect(m.tick(now: t0 + 1.5, holdingInput: false) == [.requestFull])
    #expect(m.tick(now: t0 + 2, holdingInput: false) == [])
    #expect(m.tick(now: t0 + 2.6, holdingInput: false) == [.requestFull])
    _ = m.batteryRead(now: t0 + 9)
    #expect(m.tick(now: t0 + 10, holdingInput: false) == [])
}

@Test func switchingTheStickModeCancelsAPendingBatteryRead() {
    var m = machine(.simple)
    _ = m.stickModeChanged(to: .precise, now: t0 + 1)
    _ = m.stickModeChanged(to: .simple, now: t0 + 2)
    #expect(m.receivedFull(now: t0 + 5).commands == [.requestSimple])
}

@Test func theReturnToSimpleModeIsSentOnceEvenWhenAFullReportFollowsInTheSameHandler() {
    var m = machine(.simple)
    #expect(m.batteryRead(now: t0 + 2) == [.requestSimple])
    #expect(m.receivedFull(now: t0 + 2).commands == [])
    #expect(m.receivedFull(now: t0 + 3.5).commands == [.requestSimple])
}

// MARK: - A game runs

@Test func aGameStartingWhileAPreciseJoyConSleepsAsksForFullMode() {
    var m = machine()
    _ = m.tick(now: t0 + linger, holdingInput: false)
    #expect(m.gameChanged(true, now: t0 + linger + 1) == [.requestFull])
    #expect(m.receivedFull(now: t0 + linger + 2).source == .analog)
}

@Test func aPreciseJoyConNeverSleepsWhileAGameRuns() {
    var m = machine()
    _ = m.gameChanged(true, now: t0)
    #expect(m.tick(now: t0 + linger * 10, holdingInput: false) == [])
}

@Test func whenTheLastGameQuitsThePreciseLingerStartsFromThen() {
    var m = machine()
    _ = m.gameChanged(true, now: t0)
    let end = t0 + linger * 10
    #expect(m.gameChanged(false, now: end) == [])
    #expect(m.tick(now: end + linger - 1, holdingInput: false) == [])
    #expect(m.tick(now: end + linger, holdingInput: false) == [.requestSimple])
}

@Test func aSimpleJoyConHoldsFullModeWhileAGameRunsAndReadsTheStickAsAHat() {
    var m = machine(.simple)
    _ = m.batteryRead(now: t0)
    #expect(m.gameChanged(true, now: t0 + 5) == [.requestFull])
    let (source, commands) = m.receivedFull(now: t0 + 6)
    #expect(source == .analogAsHat)
    #expect(commands == [])
    #expect(m.tick(now: t0 + 100, holdingInput: false) == [])
}

@Test func aSimpleJoyConGoesBackToSimpleWhenTheLastGameQuits() {
    var m = machine(.simple)
    _ = m.batteryRead(now: t0)
    _ = m.gameChanged(true, now: t0 + 5)
    #expect(m.gameChanged(false, now: t0 + 50) == [.requestSimple])
    #expect(m.receivedFull(now: t0 + 52).commands == [.requestSimple])
}

@Test func theBatteryReadDuringAGameDoesNotSendSimpleMode() {
    var m = machine(.simple)
    _ = m.gameChanged(true, now: t0 + 1)
    #expect(m.batteryRead(now: t0 + 2) == [])
    #expect(m.receivedFull(now: t0 + 3).commands == [])
}

@Test func aPendingBatteryReadIsNotLostWhenTheGameQuitsFirst() {
    var m = machine(.simple)
    _ = m.gameChanged(true, now: t0 + 1)
    #expect(m.gameChanged(false, now: t0 + 2) == [])
    #expect(m.batteryRead(now: t0 + 3) == [.requestSimple])
}

@Test func theSameGameStateTwiceDoesNothing() {
    var m = machine()
    #expect(m.gameChanged(false, now: t0) == [])
    _ = m.gameChanged(true, now: t0)
    #expect(m.gameChanged(true, now: t0 + 1) == [])
}

// MARK: - A lost mode request after a stick mode change

@Test func aLostFullModeRequestAfterSwitchingToPreciseIsRepeatedWithoutInput() {
    // A Joy-Con in simple mode sends no report until something is pressed, so the
    // repeat can't wait for a simple report.
    var m = machine(.simple)
    _ = m.batteryRead(now: t0)
    #expect(m.stickModeChanged(to: .precise, now: t0 + 5) == [.requestFull])
    #expect(m.tick(now: t0 + 5.5, holdingInput: false) == [])
    #expect(m.tick(now: t0 + 7, holdingInput: false) == [.requestFull])
}

@Test func theRepeatStopsOnceAFullReportConfirmsTheMode() {
    var m = machine(.simple)
    _ = m.batteryRead(now: t0)
    _ = m.stickModeChanged(to: .precise, now: t0 + 5)
    _ = m.receivedFull(now: t0 + 5.2)
    #expect(m.tick(now: t0 + 9, holdingInput: false) == [])
}

// MARK: - Review findings on the game hold

@Test func switchingToSimpleDuringAGameKeepsTheFullMode() {
    var m = machine()
    _ = m.gameChanged(true, now: t0)
    _ = m.receivedFull(now: t0 + 1)
    #expect(m.stickModeChanged(to: .simple, now: t0 + 5) == [.requestFull])
    #expect(m.receivedFull(now: t0 + 6).source == .analogAsHat)
    #expect(m.receivedFull(now: t0 + 7).commands == [])
}

@Test func aSimpleReportDuringAGameInSimpleStickModeAsksForFullModeAgain() {
    var m = machine(.simple)
    _ = m.batteryRead(now: t0)
    _ = m.gameChanged(true, now: t0 + 1)
    _ = m.receivedFull(now: t0 + 1.1)
    let (source, commands) = m.receivedSimple(now: t0 + 5)
    #expect(source == .hat)
    #expect(commands == [.requestFull])
    #expect(m.receivedSimple(now: t0 + 5.5).commands == [])
}

@Test func aLostFullRequestDuringAGameInSimpleStickModeIsRepeatedByTheTick() {
    var m = machine(.simple)
    _ = m.batteryRead(now: t0)
    _ = m.gameChanged(true, now: t0 + 1)
    #expect(m.tick(now: t0 + 1.5, holdingInput: false) == [])
    #expect(m.tick(now: t0 + 3, holdingInput: false) == [.requestFull])
    _ = m.receivedFull(now: t0 + 3.1)
    #expect(m.tick(now: t0 + 20, holdingInput: false) == [])
}

@Test func aGameStartingWhileAPreciseJoyConAwaitsFullKeepsAwaiting() {
    var m = machine()
    _ = m.receivedSimple(now: t0 + 1)
    _ = m.gameChanged(true, now: t0 + 2)
    #expect(m.receivedSimple(now: t0 + 2.1).source == .ignored)
    #expect(m.receivedFull(now: t0 + 2.2).source == .analog)
}

@Test func aGameQuittingWhilePreciseAwaitsFullStillConfirmsAndThenLingers() {
    var m = machine()
    _ = m.gameChanged(true, now: t0)
    _ = m.receivedSimple(now: t0 + 1)
    #expect(m.gameChanged(false, now: t0 + 2) == [])
    #expect(m.receivedFull(now: t0 + 2.2).source == .analog)
    #expect(m.tick(now: t0 + 2 + linger, holdingInput: false) == [.requestSimple])
}
