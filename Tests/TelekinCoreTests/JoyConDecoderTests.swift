import Testing
@testable import TelekinCore

/// A full input report 0x30 for the right Joy-Con: button bytes 3–5 and the
/// 12-bit stick at bytes 9–11, raw stick values around the centre 2048.
func rightReport(byte3: UInt8 = 0, byte4: UInt8 = 0, x: Int = 2048, y: Int = 2048) -> [UInt8] {
    var report = [UInt8](repeating: 0, count: 49)
    report[0] = 0x30
    report[3] = byte3
    report[4] = byte4
    report[9] = UInt8(x & 0xFF)
    report[10] = UInt8((x >> 8) & 0x0F) | UInt8((y & 0x0F) << 4)
    report[11] = UInt8(y >> 4)
    return report
}

let right = JoyConLayout.right

@Test func layoutsAreFoundByProductID() {
    #expect(JoyConLayout.forProductID(0x2007)?.deviceType == DeviceType(name: "Joy-Con (R)"))
    #expect(JoyConLayout.forProductID(0x2006)?.deviceType == DeviceType(name: "Joy-Con (L)"))
    #expect(JoyConLayout.forProductID(0x2009) == nil)
}

@Test func reportsOtherThanFullModeAreIgnored() {
    var report = rightReport(byte3: 0x08)
    report[0] = 0x3F
    #expect(right.decode(report, deadZonePercent: 15) == nil)
}

@Test func eachRightButtonBitIsItsInput() {
    let expected: [(UInt8, UInt8, String)] = [
        (0x01, 0, "Y"), (0x02, 0, "X"), (0x04, 0, "B"), (0x08, 0, "A"),
        (0x10, 0, "SR"), (0x20, 0, "SL"), (0x40, 0, "R"), (0x80, 0, "ZR"),
        (0, 0x02, "+"), (0, 0x04, "Stick press"), (0, 0x10, "Home"),
    ]
    for (byte3, byte4, name) in expected {
        let sample = right.decode(rightReport(byte3: byte3, byte4: byte4), deadZonePercent: 15)
        #expect(sample?.pressed == [Input.button(name)], "\(name)")
    }
}

@Test func leftButtonsUseByteFiveAndShared() {
    var report = rightReport(byte4: 0x01 | 0x20)
    report[5] = 0x02 | 0x80
    report[6...8] = report[9...11]  // left stick centred too
    let sample = JoyConLayout.left.decode(report, deadZonePercent: 15)
    #expect(sample?.pressed == [.button("−"), .button("Capture"), .button("Up"), .button("ZL")])
    #expect(JoyConLayout.left.inputs.prefix(4).map(\.name) == ["ZL", "L", "SL", "SR"])
}

@Test func stickInsideTheDeadZonePressesNothing() {
    let sample = right.decode(rightReport(x: 2048 + 150, y: 2048 - 100), deadZonePercent: 15)
    #expect(sample?.pressed == [])
    #expect(sample?.stick == StickVector(x: 0, y: 0))
}

@Test func stickPushedUpPressesUpAndTheFreeStick() {
    let sample = right.decode(rightReport(y: 2048 + 1400), deadZonePercent: 15)
    #expect(sample?.pressed == [.stick(.up), .freeStick])
    #expect(sample?.stick == StickVector(x: 0, y: 1))
}

@Test func eachDirectionFollowsTheUprightOrientation() {
    let cases: [(Int, Int, StickDirection)] = [
        (0, 900, .up), (0, -900, .down), (-900, 0, .left), (900, 0, .right),
    ]
    for (dx, dy, direction) in cases {
        let sample = right.decode(rightReport(x: 2048 + dx, y: 2048 + dy), deadZonePercent: 15)
        #expect(sample?.pressed.contains(.stick(direction)) == true, "\(direction)")
    }
}

@Test func diagonalPressesOnlyTheStrongerAxis() {
    let sample = right.decode(rightReport(x: 2048 + 700, y: 2048 + 900), deadZonePercent: 15)
    #expect(sample?.pressed == [.stick(.up), .freeStick])
}

@Test func deadZoneOfZeroPressesOnAnyDeflection() {
    let sample = right.decode(rightReport(x: 2048 + 40), deadZonePercent: 0)
    #expect(sample?.pressed == [.stick(.right), .freeStick])
}

@Test func stickVectorIsRescaledBeyondTheDeadZone() {
    // Half way between the dead zone (15 %) and full deflection.
    let halfway = Int((0.15 + 0.85 / 2) * 1400)
    let sample = right.decode(rightReport(x: 2048 + halfway), deadZonePercent: 15)
    #expect(abs((sample?.stick.x ?? 0) - 0.5) < 0.01)
}

@Test func inputsAreListedInDisplayOrder() {
    #expect(right.inputs.prefix(11).map(\.name) == ["ZR", "R", "SL", "SR", "X", "Y", "A", "B", "+", "Home", "Stick press"])
    #expect(right.inputs.suffix(5).map(\.name) == ["Stick ↑", "Stick ←", "Stick →", "Stick ↓", "Stick"])
    #expect(JoyConLayout.left.inputs.prefix(8).map(\.name) == ["ZL", "L", "SL", "SR", "Up", "Left", "Right", "Down"])
    #expect(right.inputs.last == .freeStick)
}

@Test func inputListHasButtonsDirectionsAndTheFreeStick() {
    #expect(right.inputs.count == 11 + 4 + 1)
    #expect(right.inputs.filter { $0.kind == .continuous } == [.freeStick])
    #expect(JoyConLayout.left.inputs.count == 11 + 4 + 1)
}

@Test func pressedStickStaysPressedJustInsideTheDeadZone() {
    // 14 % is inside the 15 % dead zone, but within the hysteresis band.
    let sample = right.decode(rightReport(y: 2048 + 196), deadZonePercent: 15,
                              previous: [.stick(.up), .freeStick])
    #expect(sample?.pressed == [.stick(.up), .freeStick])
    #expect(sample?.stick == StickVector(x: 0, y: 0))
}

@Test func pressedStickIsReleasedWellInsideTheDeadZone() {
    let sample = right.decode(rightReport(y: 2048 + 100), deadZonePercent: 15,
                              previous: [.stick(.up), .freeStick])
    #expect(sample?.pressed == [])
}

@Test func directionHoldsNearTheDiagonal() {
    // Slightly more right than up: stays up while up was pressed.
    let sample = right.decode(rightReport(x: 2048 + 760, y: 2048 + 700), deadZonePercent: 15,
                              previous: [.stick(.up), .freeStick])
    #expect(sample?.pressed == [.stick(.up), .freeStick])
}

@Test func directionSwitchesOnceTheOtherAxisClearlyWins() {
    let sample = right.decode(rightReport(x: 2048 + 900, y: 2048 + 500), deadZonePercent: 15,
                              previous: [.stick(.up), .freeStick])
    #expect(sample?.pressed == [.stick(.right), .freeStick])
}

@Test func calibrationScalesEachHalfAxisOnItsOwn() {
    let calibration = StickCalibration(centreX: 2000, centreY: 2100, belowX: 1300, belowY: 1200,
                                       aboveX: 1300, aboveY: 900)
    let up = right.decode(rightReport(x: 2000, y: 2100 + 900), deadZonePercent: 15, calibration: calibration)
    #expect(up?.stick == StickVector(x: 0, y: 1))
    let down = right.decode(rightReport(x: 2000, y: 2100 - 600), deadZonePercent: 0, calibration: calibration)
    #expect(down?.stick == StickVector(x: 0, y: -0.5))
}

@Test func factoryCalibrationOfTheRightStickIsParsedFromAnSPIReply() {
    // Reply 0x21 to SPI read 0x10 at 0x6046, 9 bytes: centre, below, above.
    var reply = [UInt8](repeating: 0, count: 49)
    reply[0] = 0x21
    reply[14] = 0x10
    reply[15...18] = [0x46, 0x60, 0x00, 0x00]
    reply[19] = 9
    // centre x=2000 y=2100, below x=1300 y=1200, above x=1300 y=900
    reply[20...28] = [0xD0, 0x47, 0x83, 0x14, 0x05, 0x4B, 0x14, 0x45, 0x38]
    #expect(StickCalibration.parse(spiReply: reply, side: .right)
        == StickCalibration(centreX: 2000, centreY: 2100, belowX: 1300, belowY: 1200, aboveX: 1300, aboveY: 900))
}

@Test func factoryCalibrationOfTheLeftStickHasAnotherOrder() {
    // Left at 0x603D: above, centre, below.
    var reply = [UInt8](repeating: 0, count: 49)
    reply[0] = 0x21
    reply[14] = 0x10
    reply[15...18] = [0x3D, 0x60, 0x00, 0x00]
    reply[19] = 9
    reply[20...28] = [0x14, 0x45, 0x38, 0xD0, 0x47, 0x83, 0x14, 0x05, 0x4B]
    #expect(StickCalibration.parse(spiReply: reply, side: .left)
        == StickCalibration(centreX: 2000, centreY: 2100, belowX: 1300, belowY: 1200, aboveX: 1300, aboveY: 900))
}

@Test func otherRepliesAreNoCalibration() {
    var reply = [UInt8](repeating: 0, count: 49)
    reply[0] = 0x21
    reply[14] = 0x03
    #expect(StickCalibration.parse(spiReply: reply, side: .right) == nil)
}

@Test func inputRecordingNeedsAFarStickPush() {
    #expect(Config.standard.recordingDeadZone(15) == 50)
    #expect(Config.standard.recordingDeadZone(70) == 70)
}
