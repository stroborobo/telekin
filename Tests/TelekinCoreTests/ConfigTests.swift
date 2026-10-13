import Testing
@testable import TelekinCore

@Test func configHasTheSpecDefaults() {
    let config = Config.standard
    #expect(config.defaultDeadZonePercent == 15)
    #expect(config.tapDuration == 0.3)
    #expect(config.recordingTimeout == 10)
}
