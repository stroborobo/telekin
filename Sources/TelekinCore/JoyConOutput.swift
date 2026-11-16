import Foundation

/// What Telekin sends to a Joy-Con: the subcommands, as dekuNukem's Joy-Con
/// protocol notes describe them. `JoyConOutput` wraps one in an output report.
public enum JoyConSubcommand: Equatable, Sendable {
    /// Subcommand 0x03 (set input report mode) with 0x30: the full report, with the IMU and battery.
    case fullMode
    /// Subcommand 0x03 with 0x3F: the simple HID report (buttons and hat only).
    case simpleMode
    /// Subcommand 0x10 (SPI flash read) of the 9-byte factory stick calibration.
    case readCalibration(JoyConSide)
    /// Subcommand 0x38 (Home LED) with brightness 0.
    case homeLightOff

    /// The subcommand ID and its arguments.
    public var bytes: [UInt8] {
        switch self {
        case .fullMode: return [0x03, 0x30]
        case .simpleMode: return [0x03, 0x3F]
        case let .readCalibration(side):
            // Address (little endian), the high bytes 00 00, then the length: 9 bytes.
            let address = StickCalibration.address(side: side)
            return [0x10, UInt8(address & 0xFF), UInt8(address >> 8), 0x00, 0x00, 0x09]
        case .homeLightOff: return [0x38, 0x01, 0x00, 0x00, 0x11, 0x11]
        }
    }
}

/// Builds the output reports for one Joy-Con and counts them: the packet counter
/// is per device and runs 0 to 15.
public struct JoyConOutput: Equatable, Sendable {
    private(set) var counter: UInt8 = 0

    public init() {}

    /// Output report 0x01: packet counter, neutral rumble (00 01 40 40, per
    /// side), then the subcommand, as dekuNukem's protocol notes describe it.
    public mutating func report(_ subcommand: JoyConSubcommand) -> [UInt8] {
        let report: [UInt8] = [0x01, counter, 0x00, 0x01, 0x40, 0x40, 0x00, 0x01, 0x40, 0x40] + subcommand.bytes
        counter = (counter + 1) & 0x0F
        return report
    }
}
