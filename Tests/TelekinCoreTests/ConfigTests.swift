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
