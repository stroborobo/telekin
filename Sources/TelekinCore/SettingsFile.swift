import Foundation

/// Configured device types with their dead zones and mappings, as JSON.
/// Detected-only types and live state (connections, held inputs) are not stored.
public struct SettingsFile: Sendable {
    public let url: URL

    public init(url: URL) { self.url = url }

    public struct Loaded: Sendable {
        public var devices: [KnownDeviceType]
        /// Why the file could not be read, and where it was moved.
        public var error: String?
    }

    private struct Stored: Codable {
        var version: Int
        var devices: [StoredDevice]
    }

    private struct StoredDevice: Codable {
        var deviceType: DeviceType
        var deadZonePercent: Int
        /// Missing in files written before stick modes existed: precise.
        var stickMode: StickMode?
        var mappings: [Mapping]
    }

    public func save(_ state: AppState) throws {
        let stored = Stored(version: 2, devices: state.devices.filter(\.configured).map {
            StoredDevice(deviceType: $0.deviceType, deadZonePercent: $0.deadZonePercent, stickMode: $0.stickMode,
                         mappings: $0.mappings)
        })
        try write(stored)
    }

    private func write(_ stored: Stored) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Atomic: a crash mid-write never leaves half a file.
        try encoder.encode(stored).write(to: url, options: .atomic)
    }

    /// A missing file is an empty start. A file that can't be read is moved
    /// aside (never overwritten) and reported.
    public func load() -> Loaded {
        guard var data = try? Data(contentsOf: url) else { return Loaded(devices: [], error: nil) }
        do {
            let migrated = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["version"] as? Int == 1
            if migrated { data = try migrateVersionOne(data) }
            let stored = try JSONDecoder().decode(Stored.self, from: data)
            guard stored.version == 2 else { throw Problem("unknown version \(stored.version)") }
            if let unknown = try unknownKey(in: data, known: JSONEncoder().encode(stored)) {
                throw Problem("unknown field \(unknown)")
            }
            // At once, not with the next save: the file would stay version 1 until a setting changes. The
            // backup is already in place; if this write fails the next save writes it.
            if migrated { try? write(stored) }
            return Loaded(devices: stored.devices.map { device in
                var known = KnownDeviceType(deviceType: device.deviceType,
                                        deadZonePercent: min(device.deadZonePercent, Config.standard.maxDeadZonePercent))
                known.configured = true
                known.stickMode = device.stickMode ?? .precise
                known.mappings = device.mappings
                return known
            }, error: nil)
        } catch {
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyyMMdd-HHmmss"
            let aside = url.deletingLastPathComponent()
                .appendingPathComponent("settings.broken-\(formatter.string(from: Date())).json")
            let moved = (try? FileManager.default.moveItem(at: url, to: aside)) != nil
            let reason = (error as? Problem)?.message ?? "\(error)"
            return Loaded(devices: [], error: moved
                ? "Settings could not be read (\(reason)); the file was moved to \(aside.path)."
                : "Settings could not be read (\(reason)) and could not be moved aside: \(url.path).")
        }
    }

    /// Version 1 stored key combinations as a key code, modifiers and a label.
    /// Version 2 stores modifiers and the key (a character or a named key). The
    /// version 1 file is copied to `settings.v1.json` first (kept if it is
    /// already there), so nothing is lost; `load` rewrites the file as version 2.
    private func migrateVersionOne(_ data: Data) throws -> Data {
        let backup = url.deletingLastPathComponent().appendingPathComponent("settings.v1.json")
        if !FileManager.default.fileExists(atPath: backup.path) { try data.write(to: backup, options: .atomic) }
        guard var root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw Problem("not an object") }
        var devices = root["devices"] as? [[String: Any]] ?? []
        for d in devices.indices {
            var mappings = devices[d]["mappings"] as? [[String: Any]] ?? []
            for m in mappings.indices {
                guard var action = mappings[m]["action"] as? [String: Any],
                      let keys = action["keys"] as? [String: Any],
                      let code = keys["keyCode"] as? Int, let label = keys["label"] as? String else { continue }
                let modifiers = Set((keys["modifiers"] as? [String] ?? []).compactMap(KeyModifier.init(rawValue:)))
                let combo = KeyCombo.migrated(keyCode: code, modifiers: modifiers, label: label)
                action["keys"] = ["modifiers": combo.modifiers.map(\.rawValue).sorted(), "key": combo.key]
                mappings[m]["action"] = action
            }
            devices[d]["mappings"] = mappings
        }
        root["devices"] = devices
        root["version"] = 2
        return try JSONSerialization.data(withJSONObject: root)
    }

    private struct Problem: Error {
        let message: String
        init(_ message: String) { self.message = message }
    }

    /// The first key in `data` that re-encoding the decoded value dropped, as
    /// a path like `devices[0].extra`: Codable ignores unknown keys silently.
    private func unknownKey(in data: Data, known: Data) throws -> String? {
        func walk(_ original: Any, _ reencoded: Any?, _ path: String) -> String? {
            if let dict = original as? [String: Any] {
                let other = reencoded as? [String: Any] ?? [:]
                for key in dict.keys.sorted() where !(dict[key] is NSNull) {
                    let child = path.isEmpty ? key : "\(path).\(key)"
                    guard other[key] != nil else { return child }
                    if let found = walk(dict[key]!, other[key], child) { return found }
                }
            } else if let array = original as? [Any] {
                let other = reencoded as? [Any] ?? []
                for (index, element) in array.enumerated() {
                    if let found = walk(element, index < other.count ? other[index] : nil, "\(path)[\(index)]") {
                        return found
                    }
                }
            }
            return nil
        }
        return walk(try JSONSerialization.jsonObject(with: data), try JSONSerialization.jsonObject(with: known), "")
    }
}
