import Testing
@testable import TelekinCore

/// A 0x3F report: byte 1 and 2 are buttons, byte 3 the hat; the analog bytes
/// stay at their centre value, as measured.
private func report(_ b1: UInt8 = 0, _ b2: UInt8 = 0, hat: UInt8 = 8) -> [UInt8] {
    [0x3F, b1, b2, hat, 0x00, 0x80, 0x00, 0x80, 0x00, 0x80, 0x00, 0x80]
}

private let rightJoyCon = JoyConLayout.right

// Measured 2026-10-14 on Bo's right Joy-Con (each button three times).
@Test(arguments: [
    ("Y", 0x08, 0), ("A", 0x01, 0), ("X", 0x02, 0), ("B", 0x04, 0), ("SL", 0x10, 0), ("SR", 0x20, 0),
    ("ZR", 0, 0x80), ("R", 0, 0x40), ("+", 0, 0x02), ("Home", 0, 0x10), ("Stick press", 0, 0x08),
])
func everyRightButtonHasItsOwnBitInSimpleMode(name: String, byte1: Int, byte2: Int) {
    let sample = rightJoyCon.decodeSimple(report(UInt8(byte1), UInt8(byte2)))
    #expect(sample?.pressed == [inputNamed(name)])
    #expect(sample?.hat == nil)
}

@Test func simpleModeBitsDifferFromFullMode() {
    // Full mode has Y at 0x01 and A at 0x08 in byte 3; simple mode swaps them.
    #expect(rightJoyCon.decodeSimple(report(0x01))?.pressed == [.button("A")])
    #expect(rightJoyCon.decodeSimple(report(0x08))?.pressed == [.button("Y")])
}

@Test func twoButtonsAtOnceAreBothPressed() {
    #expect(rightJoyCon.decodeSimple(report(0x01, 0x80))?.pressed == [.button("A"), .button("ZR")])
}

@Test func noButtonAndNeutralHatIsEmpty() {
    let sample = rightJoyCon.decodeSimple(report())
    #expect(sample?.pressed == [])
    #expect(sample?.hat == nil)
}

// Measured: up, left, right, down gave 2, 0, 4, 6; a full turn gave 0 to 7.
@Test(arguments: [
    (2, Hat.up), (3, .upRight), (4, .right), (5, .downRight), (6, .down), (7, .downLeft), (0, .left), (1, .upLeft),
])
func theHatGoesClockwiseFromLeftOnTheRightJoyCon(value: Int, expected: Hat) {
    #expect(rightJoyCon.decodeSimple(report(hat: UInt8(value)))?.hat == expected)
}

@Test func otherReportsAreNotSimpleMode() {
    #expect(rightJoyCon.decodeSimple([0x30] + Array(repeating: 0, count: 48)) == nil)
    #expect(rightJoyCon.decodeSimple([0x3F, 0, 0]) == nil)
}

// Measured 2026-10-18 on Bo's left Joy-Con (each button three times): the
// arrows are the right Joy-Con's face buttons turned by half a circle.
@Test(arguments: [
    ("Left", 0x01, 0), ("Down", 0x02, 0), ("Up", 0x04, 0), ("Right", 0x08, 0), ("SL", 0x10, 0), ("SR", 0x20, 0),
    ("ZL", 0, 0x80), ("L", 0, 0x40), ("−", 0, 0x01), ("Capture", 0, 0x20), ("Stick press", 0, 0x04),
])
func everyLeftButtonHasItsOwnBitInSimpleMode(name: String, byte1: Int, byte2: Int) {
    let sample = JoyConLayout.left.decodeSimple(report(UInt8(byte1), UInt8(byte2)))
    #expect(sample?.pressed == [inputNamed(name)])
    #expect(sample?.hat == nil)
}

// Measured: up, right, down, left gave 6, 0, 2, 4; a full turn counted up.
@Test(arguments: [
    (6, Hat.up), (7, .upRight), (0, .right), (1, .downRight), (2, .down), (3, .downLeft), (4, .left), (5, .upLeft),
])
func theHatGoesClockwiseFromRightOnTheLeftJoyCon(value: Int, expected: Hat) {
    #expect(JoyConLayout.left.decodeSimple(report(hat: UInt8(value)))?.hat == expected)
}
