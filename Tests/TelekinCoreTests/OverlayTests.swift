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
    let (state, outputs) = read(connected([]), 100)
    #expect(state.devices[0].runtime.batteryLevel == 100)
    #expect(outputs == [overlay(100, low: false, delay: 4.5)])
}

@Test func theSameLevelAgainChangesNothing() {
    let (first, _) = read(connected([]), 75)
    let (second, outputs) = read(first, 75)
    #expect(second == first)
    #expect(outputs == [])
}

@Test func dropsToTheLowLevelShowTheOverlayAgain() {
    var (state, _) = read(connected([]), 50)
    var outputs: [Output]
    (state, outputs) = read(state, 25)
    #expect(outputs == [overlay(25, low: true)])
    (state, outputs) = read(state, 0)
    #expect(outputs == [overlay(0, low: true)])
}

@Test func dropsAboveTheLowLevelAndRisesStaySilentButAreRemembered() {
    var (state, _) = read(connected([]), 100)
    var outputs: [Output]
    (state, outputs) = read(state, 75)
    #expect(outputs == [] && state.devices[0].runtime.batteryLevel == 75)
    (state, _) = read(state, 25)
    (state, outputs) = read(state, 50)
    #expect(outputs == [] && state.devices[0].runtime.batteryLevel == 50)
}

@Test func aReadForAnUnconnectedOrUnknownTypeChangesNothing() {
    let unplugged = AppState(settings: [DeviceSettings(deviceType: joyConR, deadZonePercent: 15)])
    #expect(read(unplugged, 50) == (unplugged, []))
    let other = DeviceType(name: "Joy-Con (L)")
    let state = connected([])
    #expect(read(state, 50, of: other) == (state, []))
}

@Test func reconnectingForgetsTheLevelSoTheNextReadShowsTheOverlay() {
    var (state, _) = read(connected([]), 50)
    (state, _) = reduce(state, .deviceDisconnected(joyConR), now: t0)
    (state, _) = reduce(state, .deviceConnected(joyConR), now: t0)
    #expect(state.devices[0].runtime.batteryLevel == nil)
    #expect(read(state, 50).1 == [overlay(50, low: false, delay: 4.5)])
}

@Test func lowMeansTheLowPercentOrBelowAndNothingIsStored() {
    let settings = DeviceSettings(deviceType: joyConR, deadZonePercent: 15)
    var known = KnownDeviceType(settings: settings)
    #expect(!known.runtime.batteryLow())
    known.runtime.batteryLevel = 50
    #expect(!known.runtime.batteryLow())
    known.runtime.batteryLevel = 25
    #expect(known.runtime.batteryLow())
    known.runtime.batteryLevel = 0
    #expect(known.runtime.batteryLow())
    #expect(AppState(devices: [known]).settings == [settings])
}

@Test func aConnectWaitsForTheSystemPillButADropShowsAtOnce() {
    #expect(Config.standard.overlayConnectDelay == 4.5)
    var (state, outputs) = read(connected([]), 25)
    #expect(outputs == [overlay(25, low: true, delay: 4.5)], "a low level on connect still waits")
    (state, outputs) = read(state, 0)
    #expect(outputs == [overlay(0, low: true, delay: 0)])
}

private let pad = DeviceType(name: "Xbox One", family: .gamepad)

@Test func aGamepadShowsTheOverlayOnceOnCrossingTheLowMarkAndOnceAtZero() {
    var state = reduce(AppState(), .deviceConnected(pad), now: t0).0
    var outputs: [Output]
    (state, outputs) = read(state, 60, of: pad)
    #expect(outputs == [.showConnectionOverlay(name: pad.name, level: 60, low: false, delay: 4.5)])
    (state, outputs) = read(state, 26, of: pad)
    #expect(outputs == [])
    (state, outputs) = read(state, 25, of: pad)
    #expect(outputs == [.showConnectionOverlay(name: pad.name, level: 25, low: true, delay: 0)])
    (state, outputs) = read(state, 24, of: pad)
    #expect(outputs == [], "not on every percent below")
    (state, outputs) = read(state, 0, of: pad)
    #expect(outputs == [.showConnectionOverlay(name: pad.name, level: 0, low: true, delay: 0)])
}

@Test func aJoyConLevelIsReadAsPercent() {
    #expect([8, 6, 4, 2, 0].map { BatteryReading(level: $0, charging: false).percent } == [100, 75, 50, 25, 0])
}
