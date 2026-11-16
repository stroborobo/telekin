import Testing
@testable import TelekinCore

private let joyConL = DeviceType(name: "Joy-Con (L)")

private func device(_ type: DeviceType, configured: Bool = false, connected: Bool = false) -> KnownDeviceType {
    var known = configured ? KnownDeviceType(settings: DeviceSettings(deviceType: type, deadZonePercent: 15))
                            : KnownDeviceType(detected: type)
    known.runtime.connectedCount = connected ? 1 : 0
    return known
}

@Test func aConnectedConfiguredTypeWinsOverAnEarlierUnconnectedOne() {
    let devices = [device(joyConL, configured: true), device(joyConR, configured: true, connected: true)]
    #expect(initialSelection(of: devices) == joyConR)
}

@Test func withoutConnectionTheFirstConfiguredTypeIsSelected() {
    let devices = [device(joyConL, configured: false, connected: true), device(joyConR, configured: true)]
    #expect(initialSelection(of: devices) == joyConR)
}

@Test func onlyDetectedTypesSelectTheFirstDetectedOne() {
    #expect(initialSelection(of: [device(joyConL, connected: true), device(joyConR, connected: true)]) == joyConL)
}

@Test func nothingKnownSelectsGeneral() {
    #expect(initialSelection(of: []) == nil)
    #expect(initialSelection(of: [device(joyConL)]) == nil)
}
