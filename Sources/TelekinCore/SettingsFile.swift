import Foundation

/// Configured device types with their dead zones and mappings, and the known apps, as JSON.
/// Detected-only types and live state (connections, held inputs) are not stored.
public struct SettingsFile: Sendable {
    public let url: URL

    public init(url: URL) { self.url = url }

    public struct Loaded: Sendable {
        public var devices: [DeviceSettings]
        public var apps: [KnownApp] = []
        /// Why the file could not be read, and where it was moved.
        public var error: String?
        /// False while an unreadable file is still in place: saving would overwrite it.
        public var canSave: Bool = true
    }

    /// Version 3 added the apps and each mapping's app, version 4 the extra modifiers, version 5 each app's `includeGeneral` (and the effect ignore), version 6 the choice per device type (`generalChoices`) with the app's value as `includeGeneralDefault`; an older Telekin moves a newer
    /// file aside rather than drop what it can't read.
    private struct Stored: Codable {
        var version: Int
        var apps: [KnownApp]
        var devices: [DeviceSettings]
    }

    public func save(_ settings: [DeviceSettings], apps: [KnownApp] = []) throws {
        try write(Stored(version: 6, apps: apps, devices: settings))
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
        var data: Data
        do {
            data = try Data(contentsOf: url)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return Loaded(devices: [], error: nil)
        } catch {
            return moveAside(because: error)
        }
        do {
            let version = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["version"] as? Int
            if version == 1 { data = try migrateVersionOne(data) }
            if version == 1 || version == 2 { data = try migrateVersionTwo(data, keeping: version == 2) }
            if version == 1 || version == 2 || version == 3 { data = try migrateVersionThree(data, keeping: version == 3) }
            if let version, (1...4).contains(version) { data = try migrateVersionFour(data, keeping: version == 4) }
            if let version, (1...5).contains(version) { data = try migrateVersionFive(data, keeping: version == 5) }
            let stored = try JSONDecoder().decode(Stored.self, from: data)
            guard stored.version == 6 else { throw Problem("unknown version \(stored.version)") }
            if let unknown = try unknownKey(in: data, known: JSONEncoder().encode(stored)) {
                throw Problem("unknown field \(unknown)")
            }
            let types = stored.devices.map(\.deviceType)
            if let twice = types.first(where: { type in types.filter { $0 == type }.count > 1 }) {
                throw Problem("device type \(twice.name) listed twice")
            }
            let mappingIDs = stored.devices.flatMap(\.mappings).map(\.id)
            if Set(mappingIDs).count != mappingIDs.count { throw Problem("a mapping id listed twice") }
            let appIDs = stored.apps.map(\.bundleID)
            if let twice = appIDs.first(where: { id in appIDs.filter { $0 == id }.count > 1 }) {
                throw Problem("app \(twice) listed twice")
            }
            if let orphan = stored.devices.lazy.flatMap(\.mappings).compactMap(\.forApp).first(where: { !appIDs.contains($0) }) {
                throw Problem("a mapping for the unknown app \(orphan)")
            }
            if let orphan = stored.devices.lazy.flatMap(\.extraModifiers).compactMap(\.forApp).first(where: { !appIDs.contains($0) }) {
                throw Problem("an extra modifier for the unknown app \(orphan)")
            }
            if let orphan = stored.devices.lazy.flatMap(\.generalChoices).map(\.app).first(where: { !appIDs.contains($0) }) {
                throw Problem("a choice for the unknown app \(orphan)")
            }
            if let device = stored.devices.first(where: { device in
                device.generalChoices.contains { choice in device.generalChoices.filter { $0.app == choice.app }.count > 1 }
            }) {
                throw Problem("two choices for one app for \(device.deviceType.name)")
            }
            if let device = stored.devices.first(where: { Set($0.extraModifiers).count != $0.extraModifiers.count }) {
                throw Problem("an extra modifier listed twice for \(device.deviceType.name)")
            }
            // At once, not with the next save: the file would stay at the old version until a setting changes. The
            // backup is already in place; if this write fails the next save writes it.
            if version != 6 { try? write(stored) }
            return Loaded(devices: stored.devices.map { device in
                var device = device
                device.deadZonePercent = max(0, min(device.deadZonePercent, Config.standard.maxDeadZonePercent))
                return device
            }, apps: stored.apps, error: nil)
        } catch {
            return moveAside(because: error)
        }
    }

    /// The file can't be used: it is moved aside, never overwritten. When even that fails the file stays in place
    /// and nothing may be saved over it.
    private func moveAside(because error: Error) -> Loaded {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let aside = url.deletingLastPathComponent()
            .appendingPathComponent("settings.broken-\(formatter.string(from: Date())).json")
        let moved = (try? FileManager.default.moveItem(at: url, to: aside)) != nil
        let reason = (error as? Problem)?.message ?? "\(error)"
        return Loaded(devices: [], error: moved
            ? "Settings could not be read (\(reason)); the file was moved to \(aside.path)."
            : "Settings could not be read (\(reason)) and could not be moved aside: \(url.path). Changes are not saved until that file is removed or can be read.",
            canSave: moved)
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

    /// Version 2 had no apps: every mapping is a general one. The version 2 file is copied to `settings.v2.json`
    /// first (kept if it is already there); a file migrated from version 1 has its own backup.
    private func migrateVersionTwo(_ data: Data, keeping: Bool) throws -> Data {
        if keeping {
            let backup = url.deletingLastPathComponent().appendingPathComponent("settings.v2.json")
            if !FileManager.default.fileExists(atPath: backup.path) { try data.write(to: backup, options: .atomic) }
        }
        guard var root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw Problem("not an object") }
        guard root["apps"] == nil else { throw Problem("unknown field apps") }
        root["apps"] = [Any]()
        root["version"] = 3
        return try JSONSerialization.data(withJSONObject: root)
    }

    /// Version 3 had no extra modifiers. The version 3 file is copied to `settings.v3.json` first (kept if it is
    /// already there); a file migrated from an older version has its own backup.
    private func migrateVersionThree(_ data: Data, keeping: Bool) throws -> Data {
        if keeping {
            let backup = url.deletingLastPathComponent().appendingPathComponent("settings.v3.json")
            if !FileManager.default.fileExists(atPath: backup.path) { try data.write(to: backup, options: .atomic) }
        }
        guard var root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw Problem("not an object") }
        let devices = root["devices"] as? [[String: Any]] ?? []
        if let index = devices.firstIndex(where: { $0["extraModifiers"] != nil }) {
            throw Problem("unknown field devices[\(index)].extraModifiers")
        }
        root["version"] = 4
        return try JSONSerialization.data(withJSONObject: root)
    }

    /// Version 4 had no `includeGeneral`: every app includes the general mappings (what the decoder defaults to). The
    /// version 4 file is copied to `settings.v4.json` first (kept if it is already there); a file migrated from an
    /// older version has its own backup.
    private func migrateVersionFour(_ data: Data, keeping: Bool) throws -> Data {
        if keeping {
            let backup = url.deletingLastPathComponent().appendingPathComponent("settings.v4.json")
            if !FileManager.default.fileExists(atPath: backup.path) { try data.write(to: backup, options: .atomic) }
        }
        guard var root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw Problem("not an object") }
        let apps = root["apps"] as? [[String: Any]] ?? []
        if let index = apps.firstIndex(where: { $0["includeGeneral"] != nil }) {
            throw Problem("unknown field apps[\(index)].includeGeneral")
        }
        root["version"] = 5
        return try JSONSerialization.data(withJSONObject: root)
    }

    /// Version 5 had one `includeGeneral` per app, for every device type. Now it is the app's default
    /// (`includeGeneralDefault`) and there are no choices. The version 5 file is copied to `settings.v5.json` first
    /// (kept if it is already there); a file migrated from an older version has its own backup.
    private func migrateVersionFive(_ data: Data, keeping: Bool) throws -> Data {
        if keeping {
            let backup = url.deletingLastPathComponent().appendingPathComponent("settings.v5.json")
            if !FileManager.default.fileExists(atPath: backup.path) { try data.write(to: backup, options: .atomic) }
        }
        guard var root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw Problem("not an object") }
        var apps = root["apps"] as? [[String: Any]] ?? []
        if let index = apps.firstIndex(where: { $0["includeGeneralDefault"] != nil }) {
            throw Problem("unknown field apps[\(index)].includeGeneralDefault")
        }
        let devices = root["devices"] as? [[String: Any]] ?? []
        if let index = devices.firstIndex(where: { $0["generalChoices"] != nil }) {
            throw Problem("unknown field devices[\(index)].generalChoices")
        }
        for index in apps.indices {
            if let value = apps[index].removeValue(forKey: "includeGeneral") { apps[index]["includeGeneralDefault"] = value }
        }
        root["apps"] = apps
        root["version"] = 6
        return try JSONSerialization.data(withJSONObject: root)
    }

    private struct Problem: Error {
        let message: String
        init(_ message: String) { self.message = message }
    }

    /// The first key in `data` that re-encoding the decoded value dropped, as
    /// a path like `devices[0].extra`: Codable ignores unknown keys silently.
    private func unknownKey(in data: Data, known: Data) throws -> String? {
        /// Spelling out a default is not an unknown field: the encoder leaves these out.
        func isDefault(_ key: String, _ value: Any) -> Bool {
            ((key == "extraModifiers" || key == "generalChoices") && (value as? [Any])?.isEmpty == true) || (key == "family" && value as? String == "joyCon")
        }
        /// Whether the values of every key both sides have are equal (arrays as sets): picks the right partner when
        /// several elements have the same keys, such as a button and a stick direction among the modifiers.
        func agrees(_ a: Any, _ b: Any) -> Bool {
            if let a = a as? [String: Any], let b = b as? [String: Any] {
                return a.allSatisfy { key, value in b[key].map { agrees(value, $0) } ?? true }
            }
            if let a = a as? [Any], let b = b as? [Any] {
                var pool = b
                for element in a {
                    guard let fit = pool.firstIndex(where: { agrees(element, $0) }) else { return false }
                    pool.remove(at: fit)
                }
                return true
            }
            return (a as AnyObject).isEqual(b)
        }
        func walk(_ original: Any, _ reencoded: Any?, _ path: String) -> String? {
            if let dict = original as? [String: Any] {
                let other = reencoded as? [String: Any] ?? [:]
                for key in dict.keys.sorted() where !(dict[key] is NSNull) {
                    let child = path.isEmpty ? key : "\(path).\(key)"
                    guard other[key] != nil else { return isDefault(key, dict[key]!) ? nil : child }
                    if let found = walk(dict[key]!, other[key], child) { return found }
                }
            } else if let array = original as? [Any] {
                // Sets (modifiers) are written in no fixed order, so each element is matched with any
                // re-encoded element it fits, not with the one at its position.
                var pool = reencoded as? [Any] ?? []
                for (index, element) in array.enumerated() {
                    let childPath = "\(path)[\(index)]"
                    if let fit = pool.firstIndex(where: { agrees(element, $0) && walk(element, $0, childPath) == nil }) {
                        pool.remove(at: fit)
                    } else {
                        let same = (reencoded as? [Any]).flatMap { index < $0.count ? $0[index] : nil }
                        return walk(element, same, childPath) ?? childPath
                    }
                }
            }
            return nil
        }
        return walk(try JSONSerialization.jsonObject(with: data), try JSONSerialization.jsonObject(with: known), "")
    }
}
