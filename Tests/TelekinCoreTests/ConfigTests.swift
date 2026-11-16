import Testing
@testable import TelekinCore

@Test func configHasTheSpecDefaults() {
    let config = Config.standard
    #expect(config.defaultDeadZonePercent == 15)
    #expect(config.tapDuration == 0.3)
    #expect(config.recordingTimeout == 10)
}

@Test func theDeadZoneIsCappedAtNinetyInStepsOfFive() {
    #expect(Config.standard.maxDeadZonePercent == 90)
    #expect(Config.standard.deadZoneStepPercent == 5)
}

@Test func theSliderSnapsToStepsWithinTheCap() {
    let config = Config.standard
    #expect(config.snappedDeadZone(17.4) == 15)
    #expect(config.snappedDeadZone(17.6) == 20)
    #expect(config.snappedDeadZone(89) == 90)
    #expect(config.snappedDeadZone(100) == 90)
    #expect(config.snappedDeadZone(-3) == 0)
}

@Test func voiceOverMovesByOneStepAndStopsAtTheEnds() {
    let config = Config.standard
    #expect(config.steppedDeadZone(15, up: true) == 20)
    #expect(config.steppedDeadZone(15, up: false) == 10)
    #expect(config.steppedDeadZone(17, up: true) == 20)
    #expect(config.steppedDeadZone(17, up: false) == 15)
    #expect(config.steppedDeadZone(90, up: true) == 90)
    #expect(config.steppedDeadZone(0, up: false) == 0)
}

@Test func theStickHysteresisAndRecordingThresholdHaveTheSpecDefaults() {
    let config = Config.standard
    #expect(config.stickReleaseBandPercent == 5)
    #expect(config.stickSwitchPercent == 25)
    #expect(config.recordingStickPercent == 50)
    #expect(config.recordingDeadZone(15) == 50)
    #expect(config.recordingDeadZone(70) == 70)
}
