import Foundation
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

@Test func aLevelAboveFullIsClampedToFull() {
    #expect(JoyConLayout.right.decodeBattery(batteryReport(0xee)) == BatteryReading(level: 8, charging: false))
}

@Test func chargingBitIsTheChargingFlag() {
    #expect(JoyConLayout.right.decodeBattery(batteryReport(0x1e)) == BatteryReading(level: 0, charging: true))
    #expect(JoyConLayout.right.decodeBattery(batteryReport(0x9e)) == BatteryReading(level: 8, charging: true))
}

@Test func simpleAndShortReportsCarryNoBattery() {
    #expect(JoyConLayout.right.decodeBattery(batteryReport(0x6e, id: 0x3F)) == nil)
    #expect(JoyConLayout.right.decodeBattery(batteryReport(0x6e, count: 2)) == nil)
}

private let rightType = DeviceType(name: "Joy-Con (R)")
private let leftType = DeviceType(name: "Joy-Con (L)")
private func reading(_ level: Int, charging: Bool = false) -> BatteryEntry {
    .reading(BatteryReading(level: level, charging: charging))
}

@Test func firstFullReportIsLoggedWithTimeTypeLevelAndCharging() {
    var log = BatteryLog()
    #expect(log.record(reading(6), for: rightType, at: "2026-11-04 12:00:00")
            == "2026-11-04 12:00:00  Joy-Con (R)  level 6, charging no")
}

@Test func theSameReadingAgainAddsNothing() {
    var log = BatteryLog()
    _ = log.record(reading(6), for: rightType, at: "t")
    #expect(log.record(reading(6), for: rightType, at: "t") == nil)
}

@Test func changedLevelAndChangedChargingFlagAreEachLoggedOnce() {
    var log = BatteryLog()
    _ = log.record(reading(6), for: rightType, at: "t")
    #expect(log.record(reading(4), for: rightType, at: "t") == "t  Joy-Con (R)  level 4, charging no")
    #expect(log.record(reading(4, charging: true), for: rightType, at: "t") == "t  Joy-Con (R)  level 4, charging yes")
    #expect(log.record(reading(4, charging: true), for: rightType, at: "t") == nil)
}

@Test func disconnectIsLoggedAndTheNextReadingAfterReconnectIsLoggedAgain() {
    var log = BatteryLog()
    _ = log.record(reading(6), for: rightType, at: "t")
    #expect(log.record(.disconnected, for: rightType, at: "t") == "t  Joy-Con (R)  disconnected")
    #expect(log.record(reading(6), for: rightType, at: "t") == "t  Joy-Con (R)  level 6, charging no")
}

@Test func deviceTypesKeepSeparateLastLines() {
    var log = BatteryLog()
    _ = log.record(reading(6), for: rightType, at: "t")
    #expect(log.record(reading(6), for: leftType, at: "t") == "t  Joy-Con (L)  level 6, charging no")
}

@Test func appenderCreatesDirectoryAndFileThenKeepsEarlierLines() throws {
    let url = try temporaryDirectory().appendingPathComponent("Logs/Telekin/battery.log")
    try appendLine("first", to: url)
    try appendLine("second", to: url)
    #expect(try String(contentsOf: url, encoding: .utf8) == "first\nsecond\n")
}

/// What the battery log gets from the reports of a session, the way the adapter feeds it: every full report's
/// battery state, then the disconnect. The lines are what `JoyConHID` wrote before the shell's one writer did.
@Test func theReportsOfASessionGiveTheLinesTheAdapterWroteBefore() {
    func lines(for layout: JoyConLayout, _ bytes: [UInt8]) -> [String] {
        var log = BatteryLog()
        var state = JoyConDeviceState(stickMode: .precise, now: t0)
        var lines: [String] = []
        for (index, byte) in bytes.enumerated() {
            let (next, result) = layout.handle(report: batteryReport(byte), state: state, deadZonePercent: 15,
                                               now: t0.addingTimeInterval(Double(index)))
            state = next
            if let battery = result.battery, let line = log.record(.reading(battery), for: layout.deviceType, at: "T") {
                lines.append(line)
            }
        }
        if let line = log.record(.disconnected, for: layout.deviceType, at: "T") { lines.append(line) }
        return lines
    }
    #expect(lines(for: .right, [0x6e, 0x6e, 0x6e, 0x4e, 0x4e, 0x2e, 0x2e]) == [
        "T  Joy-Con (R)  level 6, charging no",
        "T  Joy-Con (R)  level 4, charging no",
        "T  Joy-Con (R)  level 2, charging no",
        "T  Joy-Con (R)  disconnected",
    ])
    #expect(lines(for: .left, [0x1e, 0x9e, 0x9e]) == [
        "T  Joy-Con (L)  level 0, charging yes",
        "T  Joy-Con (L)  level 8, charging yes",
        "T  Joy-Con (L)  disconnected",
    ])
    #expect(lines(for: .left, []) == ["T  Joy-Con (L)  disconnected"])
}
