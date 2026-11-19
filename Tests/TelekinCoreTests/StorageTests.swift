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
    #expect(object?["version"] as? Int == 4)
    #expect(file.load().devices[0].mappings == [row])
}

@Test func aMigratedFileIsWrittenAsVersionFourAtOnce() throws {
    let url = try temporaryDirectory().appendingPathComponent("settings.json")
    try Data(versionOneFile.utf8).write(to: url)
    let file = SettingsFile(url: url)

    let loaded = file.load()

    let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
    #expect(object?["version"] as? Int == 4)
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
    own.forApp = "com.blizzard.worldofwarcraft"
    let general = mapping([], .button("B"), key("Return"))
    let apps = [KnownApp(bundleID: "com.blizzard.worldofwarcraft", name: "World of Warcraft"),
                KnownApp(bundleID: "com.microsoft.teams2", name: "Microsoft Teams")]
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
    #expect(object?["version"] as? Int == 4)
    #expect(SettingsFile(url: url).load().devices == loaded.devices)
    #expect(!FileManager.default.fileExists(atPath: directory.appendingPathComponent("settings.v3.json").path))
}

@Test func aVersionOneFileGoesStraightToVersionFourAndKeepsOnlyItsOwnBackup() throws {
    let directory = try temporaryDirectory()
    let url = directory.appendingPathComponent("settings.json")
    try Data(versionOneFile.utf8).write(to: url)
    #expect(SettingsFile(url: url).load().error == nil)
    #expect(FileManager.default.fileExists(atPath: directory.appendingPathComponent("settings.v1.json").path))
    #expect(!FileManager.default.fileExists(atPath: directory.appendingPathComponent("settings.v2.json").path))
    #expect(!FileManager.default.fileExists(atPath: directory.appendingPathComponent("settings.v3.json").path))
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
    #expect(object?["version"] as? Int == 4)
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
        // A version this Telekin doesn't know.
        #"{"version": 5, "apps": [], "devices": []}"#,
        // Extra modifiers in a version 3 file.
        #"{"version": 3, "apps": [], "devices": [{"deviceType": {"name": "Joy-Con (R)"}, "deadZonePercent": 15, "mappings": [], "extraModifiers": [{"input": {"name": "ZL", "stick": "none"}}]}]}"#,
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
