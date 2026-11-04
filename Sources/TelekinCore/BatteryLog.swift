import Foundation

/// What the battery log notes about a Joy-Con: a full report's battery state,
/// or that it disconnected.
public enum BatteryEntry: Equatable, Sendable {
    case reading(BatteryReading)
    case disconnected

    var text: String {
        switch self {
        case let .reading(battery): "level \(battery.level), charging \(battery.charging ? "yes" : "no")"
        case .disconnected: "disconnected"
        }
    }
}

/// Decides which lines go into the battery diagnostics log: one whenever an
/// entry differs from the last one of its device type. A disconnect is always
/// the last entry before a reconnect, so the first full report after each
/// connect differs and is logged too.
public struct BatteryLog: Sendable {
    private var last: [DeviceType: BatteryEntry] = [:]

    public init() {}

    /// The line to append (`time` is already formatted), or nil when the log
    /// already ends with this entry for the type.
    public mutating func record(_ entry: BatteryEntry, for type: DeviceType, at time: String) -> String? {
        guard last[type] != entry else { return nil }
        last[type] = entry
        return "\(time)  \(type.name)  \(entry.text)"
    }
}

/// Appends `line` and a newline to the file, creating it and its directory
/// when missing. Existing content is never read or changed.
public func appendLine(_ line: String, to url: URL) throws {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    if !FileManager.default.fileExists(atPath: url.path) {
        FileManager.default.createFile(atPath: url.path, contents: nil)
    }
    let handle = try FileHandle(forWritingTo: url)
    defer { try? handle.close() }
    try handle.seekToEnd()
    try handle.write(contentsOf: Data((line + "\n").utf8))
}
