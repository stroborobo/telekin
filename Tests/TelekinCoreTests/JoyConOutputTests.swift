import Foundation
import Testing
@testable import TelekinCore

/// What `JoyConHID` built before the Core did: output report 0x01, the packet counter, the neutral rumble and the
/// subcommand, one function per subcommand. A copy of the former adapter code, kept as the reference for the exact bytes.
private enum Former {
    static func send(_ subcommand: [UInt8], counter: inout UInt8) -> [UInt8] {
        let report: [UInt8] = [0x01, counter, 0x00, 0x01, 0x40, 0x40, 0x00, 0x01, 0x40, 0x40] + subcommand
        counter = (counter + 1) & 0x0F
        return report
    }
    static func mode(_ mode: UInt8) -> [UInt8] { [0x03, mode] }
    static func calibration(side: JoyConSide) -> [UInt8] {
        let address = StickCalibration.address(side: side)
        return [0x10, UInt8(address & 0xFF), UInt8(address >> 8), 0x00, 0x00, 0x09]
    }
    static let homeLightOff: [UInt8] = [0x38, 0x01, 0x00, 0x00, 0x11, 0x11]
}

private let neutralRumble: [UInt8] = [0x00, 0x01, 0x40, 0x40, 0x00, 0x01, 0x40, 0x40]

@Test func theSubcommandsAreTheBytesTheAdapterSent() {
    #expect(JoyConSubcommand.fullMode.bytes == [0x03, 0x30])
    #expect(JoyConSubcommand.simpleMode.bytes == [0x03, 0x3F])
    #expect(JoyConSubcommand.homeLightOff.bytes == [0x38, 0x01, 0x00, 0x00, 0x11, 0x11])
    // The factory stick calibration: 9 bytes from SPI address 0x603D (left) and 0x6046 (right), little endian.
    #expect(JoyConSubcommand.readCalibration(.left).bytes == [0x10, 0x3D, 0x60, 0x00, 0x00, 0x09])
    #expect(JoyConSubcommand.readCalibration(.right).bytes == [0x10, 0x46, 0x60, 0x00, 0x00, 0x09])
}

@Test func theFirstReportHasCounterZeroTheNeutralRumbleAndTheSubcommand() {
    var output = JoyConOutput()
    #expect(output.report(.fullMode) == [0x01, 0x00] + neutralRumble + [0x03, 0x30])
    #expect(output.report(.homeLightOff) == [0x01, 0x01] + neutralRumble + [0x38, 0x01, 0x00, 0x00, 0x11, 0x11])
}

@Test func thePacketCounterCountsToFifteenAndWrapsToZero() {
    var output = JoyConOutput()
    let counters = (0..<35).map { _ in output.report(.simpleMode)[1] }
    #expect(counters == Array((0..<35).map { UInt8($0 & 0x0F) }))
    #expect(counters[15] == 0x0F)
    #expect(counters[16] == 0x00)
}

@Test func everySubcommandOnBothSidesGivesTheFormerBytesWhileTheCounterWraps() {
    for side in [JoyConSide.left, .right] {
        let sequence: [(JoyConSubcommand, [UInt8])] = [
            (.fullMode, Former.mode(0x30)), (.homeLightOff, Former.homeLightOff), (.simpleMode, Former.mode(0x3F)),
            (.readCalibration(side), Former.calibration(side: side)),
        ]
        var output = JoyConOutput()
        var counter: UInt8 = 0
        for round in 0..<20 {
            for (subcommand, former) in sequence {
                #expect(output.report(subcommand) == Former.send(former, counter: &counter), "\(side) round \(round) \(subcommand)")
            }
        }
    }
}

@Test func eachJoyConKeepsItsOwnCounter() {
    var left = JoyConOutput()
    var right = JoyConOutput()
    _ = left.report(.fullMode)
    _ = left.report(.fullMode)
    #expect(right.report(.fullMode)[1] == 0)
    #expect(left.report(.fullMode)[1] == 2)
}
