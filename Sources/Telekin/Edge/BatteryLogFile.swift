import Foundation
import TelekinCore

/// The one writer of the battery diagnostics log: turns what `JoyConHID`
/// reports (a reading, a disconnect) into lines with `BatteryLog` and appends
/// them to the file.
final class BatteryLogFile {
    private let batteryTime: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }()
    private var batteryLog = BatteryLog()
    private let batteryLogURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/Telekin/battery.log")

    /// Diagnostics only: a failed write is logged and never stops input handling.
    func record(_ entry: BatteryEntry, of type: DeviceType) {
        guard let line = batteryLog.record(entry, for: type, at: batteryTime.string(from: Date())) else { return }
        do { try appendLine(line, to: batteryLogURL) } catch { log("battery log not written: \(error.localizedDescription)") }
    }
}
