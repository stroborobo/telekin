import Foundation
import Testing
@testable import TelekinCore

func temporaryDirectory() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

@Test func configuredDevicesSurviveARoundTripDetectedOnesDont() throws {
    var state = connected([zrA, zrAlone])
    state.devices[0].settings?.deadZonePercent = 20
    state.devices[0].runtime.held = [.button("ZR")]
    state.devices.append(KnownDeviceType(detected: DeviceType(name: "Joy-Con (L)")))
    state.devices[1].runtime.connectedCount = 1

    let file = SettingsFile(url: try temporaryDirectory().appendingPathComponent("settings.json"))
    try file.save(state.settings)
    let loaded = file.load()

    #expect(loaded.error == nil)
    #expect(loaded.devices.count == 1)
    #expect(loaded.devices[0].deviceType == joyConR)
    #expect(AppState(settings: loaded.devices).devices[0].runtime == DeviceRuntime(deviceType: joyConR))
    #expect(loaded.devices[0].deadZonePercent == 20)
    #expect(loaded.devices[0].mappings == [zrA, zrAlone])
}

@Test func aMissingFileIsAnEmptyStart() throws {
    let file = SettingsFile(url: try temporaryDirectory().appendingPathComponent("settings.json"))
    let loaded = file.load()
    #expect(loaded.devices.isEmpty)
    #expect(loaded.error == nil)
}

@Test func aBrokenFileIsMovedAsideNotOverwritten() throws {
    let directory = try temporaryDirectory()
    let url = directory.appendingPathComponent("settings.json")
    try Data("{ not json".utf8).write(to: url)

    let loaded = SettingsFile(url: url).load()

    #expect(loaded.devices.isEmpty)
    let moved = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        .filter { $0.hasPrefix("settings.broken-") }
    #expect(moved.count == 1)
    #expect(loaded.error?.contains(moved[0]) == true)
    #expect(!FileManager.default.fileExists(atPath: url.path))
}

@Test func anUnknownFieldIsAnError() throws {
    let url = try temporaryDirectory().appendingPathComponent("settings.json")
    try Data(#"{"version": 1, "devices": [], "extra": true}"#.utf8).write(to: url)
    #expect(SettingsFile(url: url).load().error != nil)
}

@Test func theStickModeSurvivesARoundTrip() throws {
    var state = connected([zrA])
    state.devices[0].settings?.stickMode = .simple
    let file = SettingsFile(url: try temporaryDirectory().appendingPathComponent("settings.json"))
    try file.save(state.settings)
    #expect(file.load().devices[0].stickMode == .simple)
}

@Test func aFileWithoutAStickModeLoadsAsPrecise() throws {
    let url = try temporaryDirectory().appendingPathComponent("settings.json")
    let json = #"{"version": 1, "devices": [{"deviceType": {"name": "Joy-Con (R)"}, "deadZonePercent": 15, "mappings": []}]}"#
    try Data(json.utf8).write(to: url)
    let loaded = SettingsFile(url: url).load()
    #expect(loaded.error == nil)
    #expect(loaded.devices[0].stickMode == .precise)
}

@Test func theFullModeLingerIsTwoMinutes() {
    #expect(Config.standard.fullModeLinger == 120)
}

// The shape of the real v1 file: key code, modifiers and a label per combination.
private let versionOneFile = """
{"version": 1, "devices": [{"deviceType": {"name": "Joy-Con (R)"}, "deadZonePercent": 15, "mappings": [
  {"id": "11111111-1111-1111-1111-111111111111", "enabled": true, "modifiers": [], "input": {"name": "A", "stick": "none"},
   "action": {"effect": "keyCombo", "keys": {"keyCode": 111, "modifiers": [], "label": "F12"}}},
  {"id": "22222222-2222-2222-2222-222222222222", "enabled": true, "modifiers": [], "input": {"name": "X", "stick": "none"},
   "action": {"effect": "keyCombo", "keys": {"keyCode": 36, "modifiers": [], "label": "↩"}}},
  {"id": "33333333-3333-3333-3333-333333333333", "enabled": true, "modifiers": [], "input": {"name": "SL", "stick": "none"},
   "action": {"effect": "keyCombo", "keys": {"keyCode": 33, "modifiers": ["shift", "command"], "label": "⇧⌘["}}},
  {"id": "44444444-4444-4444-4444-444444444444", "enabled": true, "modifiers": [], "input": {"name": "Y", "stick": "none"},
   "action": {"effect": "keyCombo", "keys": {"keyCode": 51, "modifiers": ["option"], "label": "⌥⌫"}}},
  {"id": "55555555-5555-5555-5555-555555555555", "enabled": true, "modifiers": [], "input": {"name": "B", "stick": "none"},
   "action": {"effect": "leftClick"}}
]}]}
"""

@Test func aVersionOneFileIsMigratedToKeysAsCharactersAndNames() throws {
    let url = try temporaryDirectory().appendingPathComponent("settings.json")
    try Data(versionOneFile.utf8).write(to: url)

    let loaded = SettingsFile(url: url).load()

    #expect(loaded.error == nil)
    let keys = loaded.devices[0].mappings.map { $0.action?.keys }
    #expect(keys[0] == KeyCombo(modifiers: [], key: "F12"))
    #expect(keys[1] == KeyCombo(modifiers: [], key: "Return"))
    #expect(keys[2] == KeyCombo(modifiers: [.shift, .command], key: "["))
    #expect(keys[3] == KeyCombo(modifiers: [.option], key: "Delete"))
    #expect(keys[4] == nil)
}

@Test func theVersionOneFileIsKeptAsABackupBeforeAnythingIsWritten() throws {
    let directory = try temporaryDirectory()
    let url = directory.appendingPathComponent("settings.json")
    try Data(versionOneFile.utf8).write(to: url)

    _ = SettingsFile(url: url).load()

    let backup = try Data(contentsOf: directory.appendingPathComponent("settings.v1.json"))
    #expect(String(decoding: backup, as: UTF8.self) == versionOneFile)
}

@Test func aSavedFileIsVersionFourAndLoadsAgain() throws {
    let url = try temporaryDirectory().appendingPathComponent("settings.json")
    let file = SettingsFile(url: url)
    let row = mapping([], .button("A"), key("F12"))
    try file.save(connected([row]).settings)

    let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
    #expect(object?["version"] as? Int == 6)
    #expect(file.load().devices[0].mappings == [row])
}

@Test func aMigratedFileIsWrittenAsVersionFourAtOnce() throws {
    let url = try temporaryDirectory().appendingPathComponent("settings.json")
    try Data(versionOneFile.utf8).write(to: url)
    let file = SettingsFile(url: url)

    let loaded = file.load()

    let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
    #expect(object?["version"] as? Int == 6)
    #expect(file.load().devices[0].mappings == loaded.devices[0].mappings)
}

@Test func aBackupIsNotOverwrittenByASecondMigration() throws {
    let directory = try temporaryDirectory()
    let url = directory.appendingPathComponent("settings.json")
    try Data(versionOneFile.utf8).write(to: url)
    let backup = directory.appendingPathComponent("settings.v1.json")
    try Data("older backup".utf8).write(to: backup)

    _ = SettingsFile(url: url).load()

    #expect(String(decoding: try Data(contentsOf: backup), as: UTF8.self) == "older backup")
}

@Test func aStoredDeadZoneAboveTheCapLoadsAsTheCap() throws {
    let url = try temporaryDirectory().appendingPathComponent("settings.json")
    let json = #"{"version": 1, "devices": [{"deviceType": {"name": "Joy-Con (R)"}, "deadZonePercent": 100, "mappings": []}]}"#
    try Data(json.utf8).write(to: url)
    #expect(SettingsFile(url: url).load().devices[0].deadZonePercent == 90)
}

@Test func aStoredDeadZoneBetweenTwoStepsStaysAsItIs() throws {
    let url = try temporaryDirectory().appendingPathComponent("settings.json")
    let json = #"{"version": 1, "devices": [{"deviceType": {"name": "Joy-Con (R)"}, "deadZonePercent": 17, "mappings": []}]}"#
    try Data(json.utf8).write(to: url)
    #expect(SettingsFile(url: url).load().devices[0].deadZonePercent == 17)
}

// MARK: version 3: apps

private let versionTwoFile = """
{"version": 2, "devices": [{"deviceType": {"name": "Joy-Con (R)"}, "deadZonePercent": 15, "stickMode": "precise", "mappings": [
  {"id": "6B29FC40-CA47-1067-B31D-00DD010662DA", "enabled": true, "modifiers": [],
   "input": {"name": "A", "stick": "none"}, "action": {"effect": "keyCombo", "keys": {"modifiers": [], "key": "Return"}}}
]}]}
"""

@Test func theAppsAndEachMappingsAppSurviveARoundTrip() throws {
    let url = try temporaryDirectory().appendingPathComponent("settings.json")
    let file = SettingsFile(url: url)
    var own = mapping([], .button("A"), key("Space"))
    own.forApp = "com.apple.mail"
    let general = mapping([], .button("B"), key("Return"))
    let apps = [KnownApp(bundleID: "com.apple.mail", name: "Mail"),
                KnownApp(bundleID: "com.apple.iCal", name: "Calendar")]
    try file.save(connected([own, general]).settings, apps: apps)
    let loaded = file.load()
    #expect(loaded.error == nil)
    #expect(loaded.apps == apps)
    #expect(loaded.devices[0].mappings == [own, general])
    let text = try String(contentsOf: url, encoding: .utf8)
    #expect(text.components(separatedBy: "forApp").count == 2, "a general mapping writes no app")
}

@Test func aVersionTwoFileLoadsWithEveryMappingGeneralAndNoAppAndIsKept() throws {
    let directory = try temporaryDirectory()
    let url = directory.appendingPathComponent("settings.json")
    try Data(versionTwoFile.utf8).write(to: url)
    let loaded = SettingsFile(url: url).load()
    #expect(loaded.error == nil)
    #expect(loaded.apps.isEmpty)
    #expect(loaded.devices[0].mappings.count == 1)
    #expect(loaded.devices[0].mappings[0].forApp == nil)
    #expect(loaded.devices[0].mappings[0].action == key("Return"))
    let backup = try Data(contentsOf: directory.appendingPathComponent("settings.v2.json"))
    #expect(String(decoding: backup, as: UTF8.self) == versionTwoFile)
    let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
    #expect(object?["version"] as? Int == 6)
    #expect(SettingsFile(url: url).load().devices == loaded.devices)
    #expect(!FileManager.default.fileExists(atPath: directory.appendingPathComponent("settings.v3.json").path))
}

@Test func aVersionOneFileGoesStraightToVersionFiveAndKeepsOnlyItsOwnBackup() throws {
    let directory = try temporaryDirectory()
    let url = directory.appendingPathComponent("settings.json")
    try Data(versionOneFile.utf8).write(to: url)
    #expect(SettingsFile(url: url).load().error == nil)
    #expect(FileManager.default.fileExists(atPath: directory.appendingPathComponent("settings.v1.json").path))
    #expect(!FileManager.default.fileExists(atPath: directory.appendingPathComponent("settings.v2.json").path))
    #expect(!FileManager.default.fileExists(atPath: directory.appendingPathComponent("settings.v3.json").path))
    #expect(!FileManager.default.fileExists(atPath: directory.appendingPathComponent("settings.v4.json").path))
}

private let versionThreeFile = #"{"version": 3, "apps": [{"bundleID": "x.y", "name": "A"}], "devices": [{"deviceType": {"name": "Joy-Con (R)"}, "deadZonePercent": 15, "mappings": [{"id": "6B29FC40-CA47-1067-B31D-00DD010662DA", "enabled": true, "modifiers": [], "forApp": "x.y"}]}]}"#

@Test func aVersionThreeFileLoadsWithoutExtraModifiersAndIsKept() throws {
    let directory = try temporaryDirectory()
    let url = directory.appendingPathComponent("settings.json")
    try Data(versionThreeFile.utf8).write(to: url)
    let loaded = SettingsFile(url: url).load()
    #expect(loaded.error == nil)
    #expect(loaded.apps == [KnownApp(bundleID: "x.y", name: "A")])
    #expect(loaded.devices[0].mappings[0].forApp == "x.y")
    #expect(loaded.devices[0].extraModifiers.isEmpty)
    let backup = try Data(contentsOf: directory.appendingPathComponent("settings.v3.json"))
    #expect(String(decoding: backup, as: UTF8.self) == versionThreeFile)
    let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
    #expect(object?["version"] as? Int == 6)
}

private let versionFourFile = #"{"version": 4, "apps": [{"bundleID": "x.y", "name": "A"}], "devices": [{"deviceType": {"name": "Joy-Con (R)"}, "deadZonePercent": 15, "mappings": []}]}"#

@Test func aVersionFourFileLoadsWithEveryAppIncludingTheGeneralOnesAndIsKept() throws {
    let directory = try temporaryDirectory()
    let url = directory.appendingPathComponent("settings.json")
    try Data(versionFourFile.utf8).write(to: url)
    let loaded = SettingsFile(url: url).load()
    #expect(loaded.error == nil)
    #expect(loaded.apps == [KnownApp(bundleID: "x.y", name: "A", includeGeneralDefault: true)])
    let backup = try Data(contentsOf: directory.appendingPathComponent("settings.v4.json"))
    #expect(String(decoding: backup, as: UTF8.self) == versionFourFile)
    let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
    #expect(object?["version"] as? Int == 6)
}

@Test func theAppsDefaultSurvivesARoundTrip() throws {
    let url = try temporaryDirectory().appendingPathComponent("settings.json")
    let file = SettingsFile(url: url)
    let apps = [KnownApp(bundleID: "x.y", name: "A", includeGeneralDefault: false), KnownApp(bundleID: "z", name: "B")]
    try file.save([DeviceSettings(deviceType: joyConR, deadZonePercent: 15)], apps: apps)
    #expect(file.load().apps == apps)
}

private let versionFiveFile = #"{"version": 5, "apps": [{"bundleID": "x.y", "name": "A", "includeGeneral": false}, {"bundleID": "z", "name": "B", "includeGeneral": true}], "devices": [{"deviceType": {"name": "Joy-Con (R)"}, "deadZonePercent": 15, "mappings": []}]}"#

@Test func aVersionFiveFileLoadsWithEachAppsValueAsItsDefaultAndNoChoicesAndIsKept() throws {
    let directory = try temporaryDirectory()
    let url = directory.appendingPathComponent("settings.json")
    try Data(versionFiveFile.utf8).write(to: url)
    let loaded = SettingsFile(url: url).load()
    #expect(loaded.error == nil)
    #expect(loaded.apps == [KnownApp(bundleID: "x.y", name: "A", includeGeneralDefault: false),
                            KnownApp(bundleID: "z", name: "B", includeGeneralDefault: true)])
    #expect(loaded.devices[0].generalChoices.isEmpty)
    let backup = try Data(contentsOf: directory.appendingPathComponent("settings.v5.json"))
    #expect(String(decoding: backup, as: UTF8.self) == versionFiveFile)
    let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
    #expect(object?["version"] as? Int == 6)
    let apps = object?["apps"] as? [[String: Any]]
    #expect(apps?[0]["includeGeneral"] == nil && apps?[0]["includeGeneralDefault"] as? Bool == false)
    #expect((object?["devices"] as? [[String: Any]])?[0]["generalChoices"] == nil, "written only where there are any")
}

@Test func generalChoicesSurviveARoundTripPerDeviceType() throws {
    let url = try temporaryDirectory().appendingPathComponent("settings.json")
    let file = SettingsFile(url: url)
    let apps = [KnownApp(bundleID: "x.y", name: "A"), KnownApp(bundleID: "z", name: "B", includeGeneralDefault: false)]
    var right = DeviceSettings(deviceType: joyConR, deadZonePercent: 15)
    right.generalChoices = [GeneralChoice(app: "x.y", include: false), GeneralChoice(app: "z", include: true)]
    let left = DeviceSettings(deviceType: DeviceType(name: "Joy-Con (L)"), deadZonePercent: 15)
    try file.save([right, left], apps: apps)
    let loaded = file.load()
    #expect(loaded.error == nil)
    #expect(loaded.devices[0].generalChoices == right.generalChoices)
    #expect(loaded.devices[1].generalChoices.isEmpty)
}

@Test func anIgnoreActionSurvivesARoundTrip() throws {
    let url = try temporaryDirectory().appendingPathComponent("settings.json")
    let file = SettingsFile(url: url)
    let row = mapping([], .freeStick, Action(effect: .ignore, keys: nil))
    try file.save([DeviceSettings(deviceType: joyConR, deadZonePercent: 15, mappings: [row])])
    #expect(file.load().devices[0].mappings == [row])
}

@Test func extraModifiersSurviveARoundTripAndAreWrittenOnlyWhereThereAreAny() throws {
    let url = try temporaryDirectory().appendingPathComponent("settings.json")
    let file = SettingsFile(url: url)
    let apps = [KnownApp(bundleID: "x.y", name: "A")]
    let extras = [ExtraModifier(.button("ZL")), ExtraModifier(forApp: "x.y", .button("R")), ExtraModifier(forApp: "x.y", .stick(.up))]
    let left = DeviceSettings(deviceType: DeviceType(name: "Joy-Con (L)"), deadZonePercent: 15)
    try file.save([DeviceSettings(deviceType: joyConR, deadZonePercent: 15, extraModifiers: extras), left], apps: apps)
    let loaded = file.load()
    #expect(loaded.error == nil)
    #expect(loaded.devices[0].extraModifiers == extras)
    let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
    let devices = object?["devices"] as? [[String: Any]]
    #expect(devices?[1]["extraModifiers"] == nil)
}

@Test func aFileThatDoesntAddUpIsMovedAside() throws {
    let cases = [
        // A mapping for an app the file doesn't list.
        #"{"version": 3, "apps": [], "devices": [{"deviceType": {"name": "Joy-Con (R)"}, "deadZonePercent": 15, "mappings": [{"id": "6B29FC40-CA47-1067-B31D-00DD010662DA", "enabled": true, "modifiers": [], "forApp": "x.y"}]}]}"#,
        // An app listed twice.
        #"{"version": 3, "apps": [{"bundleID": "x.y", "name": "A"}, {"bundleID": "x.y", "name": "B"}], "devices": []}"#,
        // Apps in a version 2 file.
        #"{"version": 2, "apps": [], "devices": []}"#,
        // A version below 1 is not a version either: no migration, no backup, no rewrite.
        #"{"version": 0, "apps": [], "devices": []}"#,
        #"{"version": -3, "apps": [], "devices": []}"#,
        // A version this Telekin doesn't know.
        #"{"version": 7, "apps": [], "devices": []}"#,
        // Extra modifiers in a version 3 file.
        #"{"version": 3, "apps": [], "devices": [{"deviceType": {"name": "Joy-Con (R)"}, "deadZonePercent": 15, "mappings": [], "extraModifiers": [{"input": {"name": "ZL", "stick": "none"}}]}]}"#,
        // includeGeneral in a version 4 file.
        #"{"version": 4, "apps": [{"bundleID": "x.y", "name": "A", "includeGeneral": false}], "devices": []}"#,
        // A choice in a version 5 file, and the default's new name in one.
        #"{"version": 5, "apps": [{"bundleID": "x.y", "name": "A"}], "devices": [{"deviceType": {"name": "Joy-Con (R)"}, "deadZonePercent": 15, "mappings": [], "generalChoices": [{"app": "x.y", "include": false}]}]}"#,
        #"{"version": 5, "apps": [{"bundleID": "x.y", "name": "A", "includeGeneralDefault": false}], "devices": []}"#,
        // A choice for an app the file doesn't list, and two choices for one app.
        #"{"version": 6, "apps": [], "devices": [{"deviceType": {"name": "Joy-Con (R)"}, "deadZonePercent": 15, "mappings": [], "generalChoices": [{"app": "x.y", "include": false}]}]}"#,
        #"{"version": 6, "apps": [{"bundleID": "x.y", "name": "A"}], "devices": [{"deviceType": {"name": "Joy-Con (R)"}, "deadZonePercent": 15, "mappings": [], "generalChoices": [{"app": "x.y", "include": false}, {"app": "x.y", "include": true}]}]}"#,
        // An extra modifier for an app the file doesn't list.
        #"{"version": 4, "apps": [], "devices": [{"deviceType": {"name": "Joy-Con (R)"}, "deadZonePercent": 15, "mappings": [], "extraModifiers": [{"forApp": "x.y", "input": {"name": "ZL", "stick": "none"}}]}]}"#,
        // The same extra modifier twice.
        #"{"version": 4, "apps": [], "devices": [{"deviceType": {"name": "Joy-Con (R)"}, "deadZonePercent": 15, "mappings": [], "extraModifiers": [{"input": {"name": "ZL", "stick": "none"}}, {"input": {"name": "ZL", "stick": "none"}}]}]}"#,
        // The free stick as an extra modifier.
        #"{"version": 4, "apps": [], "devices": [{"deviceType": {"name": "Joy-Con (R)"}, "deadZonePercent": 15, "mappings": [], "extraModifiers": [{"input": {"name": "Stick", "stick": "free"}}]}]}"#,
    ]
    for json in cases {
        let url = try temporaryDirectory().appendingPathComponent("settings.json")
        try Data(json.utf8).write(to: url)
        let loaded = SettingsFile(url: url).load()
        #expect(loaded.error != nil, "\(json)")
        #expect(loaded.devices.isEmpty && loaded.apps.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: url.path), "moved aside")
    }
}

// MARK: 1.5.1: what a file may contain

private func writeRaw(_ json: String) throws -> URL {
    let url = try temporaryDirectory().appendingPathComponent("settings.json")
    try Data(json.utf8).write(to: url)
    return url
}

@Test func anUnreadableFileIsMovedAsideNotTakenForMissing() throws {
    let directory = try temporaryDirectory()
    let url = directory.appendingPathComponent("settings.json")
    try Data(#"{"version": 4, "apps": [], "devices": []}"#.utf8).write(to: url)
    try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: url.path)

    let loaded = SettingsFile(url: url).load()

    #expect(loaded.error != nil)
    #expect(!FileManager.default.fileExists(atPath: url.path))
    let moved = try FileManager.default.contentsOfDirectory(atPath: directory.path).filter { $0.hasPrefix("settings.broken-") }
    #expect(moved.count == 1)
}

@Test func anUnreadableFileThatCantBeMovedStaysAndBlocksSaving() throws {
    let directory = try temporaryDirectory()
    let url = directory.appendingPathComponent("settings.json")
    try Data(#"{"version": 4, "apps": [], "devices": []}"#.utf8).write(to: url)
    try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: url.path)
    try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: directory.path)
    defer {
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: directory.path)
        try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: url.path)
    }

    let loaded = SettingsFile(url: url).load()

    #expect(loaded.devices.isEmpty)
    #expect(loaded.error?.contains("could not be moved aside") == true)
    #expect(loaded.canSave == false)
    #expect(FileManager.default.fileExists(atPath: url.path))
}

@Test func aMissingFileCanBeSaved() throws {
    #expect(SettingsFile(url: try temporaryDirectory().appendingPathComponent("settings.json")).load().canSave)
}

@Test func theOrderOfAMappingsModifiersDoesNotMatterToTheUnknownFieldCheck() throws {
    let url = try temporaryDirectory().appendingPathComponent("settings.json")
    let row = mapping([.stick(.up), .button("A"), .button("ZL")], .button("B"), key("F5", 96))
    let file = SettingsFile(url: url)
    try file.save([DeviceSettings(deviceType: joyConR, deadZonePercent: 15, mappings: [row])])
    let original = try Data(contentsOf: url)

    // Every permutation of the modifiers, as an older Telekin may have written them.
    var root = try #require(JSONSerialization.jsonObject(with: original) as? [String: Any])
    var devices = try #require(root["devices"] as? [[String: Any]])
    var mappings = try #require(devices[0]["mappings"] as? [[String: Any]])
    let modifiers = try #require(mappings[0]["modifiers"] as? [Any])
    for shift in 0..<modifiers.count {
        mappings[0]["modifiers"] = Array(modifiers[shift...] + modifiers[..<shift])
        devices[0]["mappings"] = mappings
        root["devices"] = devices
        try JSONSerialization.data(withJSONObject: root).write(to: url)
        let loaded = file.load()
        #expect(loaded.error == nil, "shift \(shift)")
        #expect(loaded.devices[0].mappings == [row])
    }
}

@Test func everySetIsWrittenInOneFixedOrder() throws {
    // Sets of up to five modifiers, built in many insertion orders: a set's iteration order is not fixed, the bytes are.
    let all: [KeyModifier] = [.command, .shift, .option, .control, .function]
    let menuOrder = "fn control option shift command".split(separator: " ").map(String.init)
    for rotation in 0..<5 {
        for size in 2...5 {
            let chosen = Array((all[rotation...] + all[..<rotation]).prefix(size))
            var set = Set<KeyModifier>()
            for modifier in chosen.reversed() { set.insert(modifier) }
            let json = String(decoding: try JSONEncoder().encode(KeyCombo(modifiers: set, key: "K")), as: UTF8.self)
            let written = try #require(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])["modifiers"] as? [String]
            #expect(written == menuOrder.filter(Set(chosen.map(\.rawValue)).contains), "\(json)")
        }
    }
}

@Test func theSameSettingsAreAlwaysWrittenAsTheSameBytes() throws {
    let row = mapping([.stick(.up), .button("A"), .button("ZL")], .button("B"), key("F5", 96))
    let settings = [DeviceSettings(deviceType: joyConR, deadZonePercent: 15, mappings: [row])]
    let first = try temporaryDirectory().appendingPathComponent("a.json")
    try SettingsFile(url: first).save(settings)
    let expected = try Data(contentsOf: first)
    for _ in 0..<20 {
        let again = try temporaryDirectory().appendingPathComponent("b.json")
        try SettingsFile(url: again).save(settings)
        #expect(try Data(contentsOf: again) == expected)
    }
}

@Test func aGamepadMappingsModifiersLoadInEitherOrder() throws {
    let pad = DeviceType(name: "Xbox One", family: .gamepad)
    let stickUp = try #require(GamepadLayout.stickInput(.left, .up).asModifier)
    // The buttons sort before and after the stick direction in the written file: both orders of the file are
    // tried against both orders of the written one.
    for name in ["Button A", "Left Shoulder", "Direction Pad Up", "Right Trigger", "Button Menu"] {
    let button = try #require(Input.button(name).asModifier)
    let row = mapping([stickUp, button], .button("Button B"), key("F5", 96))
    let url = try temporaryDirectory().appendingPathComponent("settings.json")
    let file = SettingsFile(url: url)
    try file.save([DeviceSettings(deviceType: pad, deadZonePercent: 15, mappings: [row])])
    var root = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    var devices = try #require(root["devices"] as? [[String: Any]])
    var mappings = try #require(devices[0]["mappings"] as? [[String: Any]])
    let modifiers = try #require(mappings[0]["modifiers"] as? [Any])
    #expect(modifiers.count == 2)
    for order in [modifiers, modifiers.reversed()] {
        mappings[0]["modifiers"] = order
        devices[0]["mappings"] = mappings
        root["devices"] = devices
        try JSONSerialization.data(withJSONObject: root).write(to: url)
        let loaded = file.load()
        #expect(loaded.error == nil, "\(loaded.error ?? "")")
        #expect(loaded.devices.first?.mappings == [row])
    }
    }
}

@Test func aRealUnknownFieldInsideAModifierElementIsStillFound() throws {
    let url = try temporaryDirectory().appendingPathComponent("settings.json")
    let row = mapping([.button("A"), .button("ZL")], .button("B"), key("F5", 96))
    try SettingsFile(url: url).save([DeviceSettings(deviceType: joyConR, deadZonePercent: 15, mappings: [row])])
    var root = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    var devices = try #require(root["devices"] as? [[String: Any]])
    var mappings = try #require(devices[0]["mappings"] as? [[String: Any]])
    var modifiers = try #require(mappings[0]["modifiers"] as? [[String: Any]])
    modifiers[1]["surprise"] = true
    mappings[0]["modifiers"] = modifiers
    devices[0]["mappings"] = mappings
    root["devices"] = devices
    try JSONSerialization.data(withJSONObject: root).write(to: url)
    let loaded = SettingsFile(url: url).load()
    #expect(loaded.error?.contains("surprise") == true, "\(loaded.error ?? "no error")")
}

@Test func aDeviceTypeListedTwiceOrADuplicateMappingIdIsMovedAside() throws {
    let device = #"{"deviceType": {"name": "Joy-Con (R)"}, "deadZonePercent": 15, "mappings": []}"#
    let mapping = #"{"id": "6B29FC40-CA47-1067-B31D-00DD010662DA", "enabled": true, "modifiers": []}"#
    let cases = [
        #"{"version": 4, "apps": [], "devices": [\#(device), \#(device)]}"#,
        #"{"version": 4, "apps": [], "devices": [{"deviceType": {"name": "Joy-Con (R)"}, "deadZonePercent": 15, "mappings": [\#(mapping), \#(mapping)]}]}"#,
    ]
    for json in cases {
        let url = try writeRaw(json)
        #expect(SettingsFile(url: url).load().error != nil, "\(json)")
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }
}

@Test func aDeadZoneIsClampedAtBothEnds() throws {
    let negative = try writeRaw(#"{"version": 4, "apps": [], "devices": [{"deviceType": {"name": "Joy-Con (R)"}, "deadZonePercent": -5, "mappings": []}]}"#)
    #expect(SettingsFile(url: negative).load().devices[0].deadZonePercent == 0)
    let high = try writeRaw(#"{"version": 4, "apps": [], "devices": [{"deviceType": {"name": "Joy-Con (R)"}, "deadZonePercent": 500, "mappings": []}]}"#)
    #expect(SettingsFile(url: high).load().devices[0].deadZonePercent == Config.standard.maxDeadZonePercent)
}

@Test func aFileThatSpellsOutDefaultsLoads() throws {
    let json = #"{"version": 4, "apps": [], "devices": [{"deviceType": {"name": "Joy-Con (R)", "family": "joyCon"}, "deadZonePercent": 15, "mappings": [], "extraModifiers": []}]}"#
    let loaded = SettingsFile(url: try writeRaw(json)).load()
    #expect(loaded.error == nil)
    #expect(loaded.devices.count == 1)
}
