import Foundation
import Testing
@testable import TelekinCore

private func overlay(_ level: Int, low: Bool, delay: TimeInterval = 0) -> Output {
    .showConnectionOverlay(name: joyConR.name, level: level, low: low, delay: delay)
}

private func read(_ state: AppState, _ level: Int, of type: DeviceType = joyConR) -> (AppState, [Output]) {
    reduce(state, .batteryRead(type, level: level), now: t0)
}

@Test func theFirstReadAfterConnectShowsTheOverlayWhateverTheLevel() {
    let (state, outputs) = read(connected([]), 8)
    #expect(state.devices[0].batteryLevel == 8)
    #expect(outputs == [overlay(8, low: false, delay: 4.5)])
}

@Test func theSameLevelAgainChangesNothing() {
    let (first, _) = read(connected([]), 6)
    let (second, outputs) = read(first, 6)
    #expect(second == first)
    #expect(outputs == [])
}

@Test func dropsToTheLowLevelShowTheOverlayAgain() {
    var (state, _) = read(connected([]), 4)
    var outputs: [Output]
    (state, outputs) = read(state, 2)
    #expect(outputs == [overlay(2, low: true)])
    (state, outputs) = read(state, 0)
    #expect(outputs == [overlay(0, low: true)])
}

@Test func dropsAboveTheLowLevelAndRisesStaySilentButAreRemembered() {
    var (state, _) = read(connected([]), 8)
    var outputs: [Output]
    (state, outputs) = read(state, 6)
    #expect(outputs == [] && state.devices[0].batteryLevel == 6)
    (state, _) = read(state, 2)
    (state, outputs) = read(state, 4)
    #expect(outputs == [] && state.devices[0].batteryLevel == 4)
}

@Test func aReadForAnUnconnectedOrUnknownTypeChangesNothing() {
    var known = KnownDeviceType(deviceType: joyConR, deadZonePercent: 15)
    known.configured = true
    let unplugged = AppState(devices: [known])
    #expect(read(unplugged, 4) == (unplugged, []))
    let other = DeviceType(name: "Joy-Con (L)")
    let state = connected([])
    #expect(read(state, 4, of: other) == (state, []))
}

@Test func reconnectingForgetsTheLevelSoTheNextReadShowsTheOverlay() {
    var (state, _) = read(connected([]), 4)
    (state, _) = reduce(state, .deviceDisconnected(joyConR), now: t0)
    (state, _) = reduce(state, .deviceConnected(joyConR), now: t0)
    #expect(state.devices[0].batteryLevel == nil)
    #expect(read(state, 4).1 == [overlay(4, low: false, delay: 4.5)])
}

@Test func lowMeansTheLowLevelOrBelowAndNothingIsStored() {
    var known = KnownDeviceType(deviceType: joyConR, deadZonePercent: 15)
    known.configured = true
    #expect(!known.batteryLow())
    known.batteryLevel = 4
    #expect(!known.batteryLow())
    known.batteryLevel = 2
    #expect(known.batteryLow())
    known.batteryLevel = 0
    #expect(known.batteryLow())
    #expect(AppState(devices: [known]).persistentDevices[0].batteryLevel == nil)
}

@Test func aConnectWaitsForTheSystemPillButADropShowsAtOnce() {
    #expect(Config.standard.overlayConnectDelay == 4.5)
    var (state, outputs) = read(connected([]), 2)
    #expect(outputs == [overlay(2, low: true, delay: 4.5)], "a low level on connect still waits")
    (state, outputs) = read(state, 0)
    #expect(outputs == [overlay(0, low: true, delay: 0)])
}
