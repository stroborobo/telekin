import Testing
@testable import TelekinCore

/// A full report whose battery byte (byte 2, report ID counted as byte 0) is `byte`.
func batteryReport(_ byte: UInt8, id: UInt8 = 0x30, count: Int = 49) -> [UInt8] {
    var report = [UInt8](repeating: 0, count: count)
    report[0] = id
    if count > 2 { report[2] = byte }
    return report
}

@Test func measuredByteIsLevelSixNotCharging() {
    // 0x6e measured on the right Joy-Con, 2026-10-22.
    #expect(JoyConLayout.right.decodeBattery(batteryReport(0x6e)) == BatteryReading(level: 6, charging: false))
}

@Test func eachBatteryLevelDecodes() {
    for (nibble, level) in [(0x0, 0), (0x2, 2), (0x4, 4), (0x6, 6), (0x8, 8)] {
        let reading = JoyConLayout.left.decodeBattery(batteryReport(UInt8(nibble << 4)))
        #expect(reading == BatteryReading(level: level, charging: false), "level \(level)")
    }
}

@Test func chargingBitIsTheChargingFlag() {
    #expect(JoyConLayout.right.decodeBattery(batteryReport(0x1e)) == BatteryReading(level: 0, charging: true))
    #expect(JoyConLayout.right.decodeBattery(batteryReport(0x9e)) == BatteryReading(level: 8, charging: true))
}

@Test func simpleAndShortReportsCarryNoBattery() {
    #expect(JoyConLayout.right.decodeBattery(batteryReport(0x6e, id: 0x3F)) == nil)
    #expect(JoyConLayout.right.decodeBattery(batteryReport(0x6e, count: 2)) == nil)
}
