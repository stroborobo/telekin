import Foundation

/// The cache file with what each gamepad device type's device described last
/// (its input names and symbols): Telekin's own file under
/// `~/Library/Caches`, never the settings file. The cache can be lost at any
/// time, so a file that is missing or can't be read counts as empty, without a
/// message, and the next write replaces it; nothing else depends on it.
public struct LabelCacheFile: Sendable {
    public let url: URL

    public init(url: URL) { self.url = url }

    private struct Stored: Codable {
        var version: Int
        var gamepads: [Entry]
    }

    private struct Entry: Codable {
        var deviceType: DeviceType
        var labels: InputLabels
    }

    /// Joy-Cons have fixed symbols and no entry.
    public func load() -> [DeviceType: InputLabels] {
        guard let data = try? Data(contentsOf: url), let stored = try? JSONDecoder().decode(Stored.self, from: data),
              stored.version == 1 else { return [:] }
        return Dictionary(stored.gamepads.filter { $0.deviceType.family == .gamepad }.map { ($0.deviceType, $0.labels) },
                          uniquingKeysWith: { _, last in last })
    }

    public func save(_ cache: [DeviceType: InputLabels]) throws {
        let entries = cache.filter { $0.key.family == .gamepad }
            .map { Entry(deviceType: $0.key, labels: $0.value) }
            .sorted { $0.deviceType.name < $1.deviceType.name }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Atomic: a crash mid-write never leaves half a file.
        try encoder.encode(Stored(version: 1, gamepads: entries)).write(to: url, options: .atomic)
    }
}
